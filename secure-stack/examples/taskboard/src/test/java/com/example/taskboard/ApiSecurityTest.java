package com.example.taskboard;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.interfaces.RSAPublicKey;
import java.time.Instant;
import java.util.Date;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Primary;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.test.web.servlet.MockMvc;

/** The API takes only a valid token from the realm, meant for Taskboard, with the role the call needs. */
@SpringBootTest
@AutoConfigureMockMvc
class ApiSecurityTest {

    static final KeyPair KEYS = keys();
    static final String ISSUER = "http://login.localhost:8000/realms/secure-stack";

    /** The realm's signing key, replaced by a test key; the same validators as in production. */
    @TestConfiguration
    static class TestKeys {
        @Bean
        @Primary
        JwtDecoder testDecoder() {
            NimbusJwtDecoder decoder = NimbusJwtDecoder.withPublicKey((RSAPublicKey) KEYS.getPublic()).build();
            decoder.setJwtValidator(SecurityConfig.validators(ISSUER));
            return decoder;
        }
    }

    @Autowired
    MockMvc mvc;

    @Test
    void noTokenIsRefused() throws Exception {
        mvc.perform(get("/api/tasks/due")).andExpect(status().isUnauthorized());
    }

    @Test
    void anInvalidTokenIsRefused() throws Exception {
        mvc.perform(get("/api/tasks/due").header("Authorization", "Bearer not-a-token")).andExpect(status().isUnauthorized());
    }

    @Test
    void theBotReadsDueTasksAndReminds() throws Exception {
        String token = token(Map.of(), "reminder-bot");
        mvc.perform(get("/api/tasks/due").header("Authorization", "Bearer " + token)).andExpect(status().isOk());
        mvc.perform(post("/api/tasks/1/reminders").header("Authorization", "Bearer " + token)).andExpect(status().isOk());
    }

    @Test
    void anExpiredTokenIsRefused() throws Exception {
        String token = token(Map.of("exp", Date.from(Instant.now().minusSeconds(600))), "reminder-bot");
        mvc.perform(get("/api/tasks/due").header("Authorization", "Bearer " + token)).andExpect(status().isUnauthorized());
    }

    @Test
    void aTokenForAnotherAudienceIsRefused() throws Exception {
        String token = token(Map.of("aud", List.of("another-app")), "reminder-bot");
        mvc.perform(get("/api/tasks/due").header("Authorization", "Bearer " + token)).andExpect(status().isUnauthorized());
    }

    @Test
    void aTokenFromAnotherIssuerIsRefused() throws Exception {
        String token = token(Map.of("iss", "http://elsewhere.example/realms/x"), "reminder-bot");
        mvc.perform(get("/api/tasks/due").header("Authorization", "Bearer " + token)).andExpect(status().isUnauthorized());
    }

    @Test
    void aViewerCannotSendReminders() throws Exception {
        String token = token(Map.of(), "viewer");
        mvc.perform(get("/api/tasks").header("Authorization", "Bearer " + token)).andExpect(status().isOk());
        mvc.perform(post("/api/tasks/1/reminders").header("Authorization", "Bearer " + token)).andExpect(status().isForbidden());
    }

    @Test
    void aTokenWithNoRoleIsForbidden() throws Exception {
        String token = token(Map.of(), "offline_access");
        mvc.perform(get("/api/tasks").header("Authorization", "Bearer " + token)).andExpect(status().isForbidden());
    }

    static String token(Map<String, Object> override, String role) throws Exception {
        JWTClaimsSet.Builder claims = new JWTClaimsSet.Builder()
                .issuer(ISSUER)
                .subject("service-account-reminder-bot")
                .audience(List.of("taskboard", "account"))
                .issueTime(new Date())
                .expirationTime(Date.from(Instant.now().plusSeconds(300)))
                .claim("realm_access", Map.of("roles", List.of(role)));
        override.forEach(claims::claim);
        SignedJWT jwt = new SignedJWT(new JWSHeader(JWSAlgorithm.RS256), claims.build());
        jwt.sign(new RSASSASigner(KEYS.getPrivate()));
        return jwt.serialize();
    }

    static KeyPair keys() {
        try {
            KeyPairGenerator g = KeyPairGenerator.getInstance("RSA");
            g.initialize(2048);
            return g.generateKeyPair();
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }
}
