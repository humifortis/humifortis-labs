package com.example.taskboard;

import java.util.Map;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.oauth2.client.oidc.web.logout.OidcClientInitiatedLogoutSuccessHandler;
import org.springframework.security.oauth2.client.registration.ClientRegistration;
import org.springframework.security.oauth2.client.registration.ClientRegistrationRepository;
import org.springframework.security.oauth2.client.registration.InMemoryClientRegistrationRepository;
import org.springframework.security.oauth2.client.web.DefaultOAuth2AuthorizationRequestResolver;
import org.springframework.security.oauth2.client.web.OAuth2AuthorizationRequestCustomizers;
import org.springframework.security.oauth2.core.AuthorizationGrantType;
import org.springframework.security.oauth2.core.DelegatingOAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidator;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.security.oauth2.jwt.JwtValidators;
import org.springframework.security.oauth2.jwt.NimbusJwtDecoder;
import org.springframework.security.web.SecurityFilterChain;

/**
 * Taskboard's whole security: sign-in with Keycloak for the pages (Authorization Code with PKCE), token validation for the API,
 * roles from Keycloak. There is no password, no MFA and no risk logic here: Keycloak and Humifortis do that at login.
 */
@Configuration
public class SecurityConfig {

    /** The audience Keycloak writes into tokens meant for Taskboard's API (the realm's audience mapper). */
    static final String AUDIENCE = "taskboard";

    /** Keycloak as Taskboard's sign-in provider: the browser goes to its public address, the server to its private one. */
    @Bean
    ClientRegistrationRepository clientRegistrations(TaskboardProperties props) {
        TaskboardProperties.Keycloak kc = props.keycloak();
        ClientRegistration keycloak = ClientRegistration.withRegistrationId("keycloak")
                .clientId(kc.clientId())
                .clientSecret(kc.clientSecret())
                .authorizationGrantType(AuthorizationGrantType.AUTHORIZATION_CODE)
                .redirectUri(props.appUrl() + "/login/oauth2/code/keycloak")
                .scope("openid", "profile", "email")
                .issuerUri(kc.issuer())
                .authorizationUri(kc.publicUrl() + "/realms/" + kc.realm() + "/protocol/openid-connect/auth")
                .tokenUri(kc.internal("token"))
                .jwkSetUri(kc.internal("certs"))
                .userInfoUri(kc.internal("userinfo"))
                .userNameAttributeName("preferred_username")
                .providerConfigurationMetadata(Map.of("end_session_endpoint",
                        kc.publicUrl() + "/realms/" + kc.realm() + "/protocol/openid-connect/logout"))
                .build();
        return new InMemoryClientRegistrationRepository(keycloak);
    }

    /** The API's tokens: signed by the realm (its keys, fetched privately), issued by it, meant for Taskboard, not expired. */
    @Bean
    JwtDecoder jwtDecoder(TaskboardProperties props) {
        NimbusJwtDecoder decoder = NimbusJwtDecoder.withJwkSetUri(props.keycloak().internal("certs")).build();
        decoder.setJwtValidator(validators(props.keycloak().issuer()));
        return decoder;
    }

    /** Issuer, expiry and audience: the checks every API token passes. */
    static OAuth2TokenValidator<Jwt> validators(String issuer) {
        OAuth2TokenValidator<Jwt> audience = jwt -> jwt.getAudience() != null && jwt.getAudience().contains(AUDIENCE)
                ? OAuth2TokenValidatorResult.success()
                : OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token", "The token is not meant for Taskboard", null));
        return new DelegatingOAuth2TokenValidator<>(JwtValidators.createDefaultWithIssuer(issuer), audience);
    }

    /** The REST API: a bearer token, a role per action, no session. */
    @Bean
    @Order(1)
    SecurityFilterChain api(HttpSecurity http) throws Exception {
        http.securityMatcher("/api/**")
                .authorizeHttpRequests(a -> a
                        .requestMatchers(HttpMethod.GET, "/api/tasks", "/api/tasks/due")
                            .hasAnyRole("viewer", "member", "admin", "reminder-bot")
                        .requestMatchers(HttpMethod.POST, "/api/tasks/*/reminders").hasRole("reminder-bot")
                        .anyRequest().denyAll())
                .oauth2ResourceServer(o -> o.jwt(j -> j.jwtAuthenticationConverter(KeycloakRoles::jwt)))
                .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .csrf(c -> c.disable());
        return http.build();
    }

    /** The pages: sign-in with Keycloak, roles from the ID token, logout that ends the Keycloak session too. */
    @Bean
    @Order(2)
    SecurityFilterChain web(HttpSecurity http, ClientRegistrationRepository clients, TaskboardProperties props) throws Exception {
        DefaultOAuth2AuthorizationRequestResolver resolver =
                new DefaultOAuth2AuthorizationRequestResolver(clients, "/oauth2/authorization");
        resolver.setAuthorizationRequestCustomizer(OAuth2AuthorizationRequestCustomizers.withPkce());

        OidcClientInitiatedLogoutSuccessHandler logout = new OidcClientInitiatedLogoutSuccessHandler(clients);
        logout.setPostLogoutRedirectUri(props.appUrl() + "/signed-out");

        http.authorizeHttpRequests(a -> a
                        .requestMatchers("/actuator/health", "/signed-out").permitAll()
                        .anyRequest().authenticated())
                .oauth2Login(o -> o
                        .authorizationEndpoint(e -> e.authorizationRequestResolver(StepUp.resolver(resolver)))
                        .successHandler(StepUp.successHandler())
                        .userInfoEndpoint(u -> u.userAuthoritiesMapper(KeycloakRoles::mapOidc)))
                .logout(l -> l.logoutSuccessHandler(logout));
        return http.build();
    }
}
