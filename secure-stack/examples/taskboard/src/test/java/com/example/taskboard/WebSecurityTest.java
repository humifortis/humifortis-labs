package com.example.taskboard;

import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.oidcLogin;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.flash;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.redirectedUrl;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.OidcLoginRequestPostProcessor;
import org.springframework.test.web.servlet.MockMvc;

/** Roles from Keycloak decide each action; the two sensitive actions also need a fresh MFA (acr "mfa"). */
@SpringBootTest
@AutoConfigureMockMvc
class WebSecurityTest {

    @Autowired
    MockMvc mvc;

    @Test
    void aSignedOutVisitorIsSentToKeycloak() throws Exception {
        mvc.perform(get("/")).andExpect(status().is3xxRedirection());
    }

    @Test
    void aViewerCannotAddATask() throws Exception {
        mvc.perform(post("/tasks").param("list", "Later").param("title", "x").with(csrf()).with(as("viewer")))
                .andExpect(redirectedUrl("/"))
                .andExpect(flash().attribute("error", "Only a member or an admin can add a task."));
    }

    @Test
    void aMemberCannotExport() throws Exception {
        mvc.perform(get("/export").with(as("member")))
                .andExpect(redirectedUrl("/"))
                .andExpect(flash().attribute("error", "Only an admin can export the tasks."));
    }

    @Test
    void anAdminWithoutMfaIsAskedForItBeforeTheExport() throws Exception {
        mvc.perform(get("/export").with(as("admin")))
                .andExpect(redirectedUrl("/oauth2/authorization/keycloak"));
    }

    @Test
    void anAdminWhoseMfaIsOldIsAskedAgain() throws Exception {
        mvc.perform(get("/export").with(as("admin", "mfa", Instant.now().minus(StepUp.FRESH).minusSeconds(60))))
                .andExpect(redirectedUrl("/oauth2/authorization/keycloak"));
    }

    @Test
    void anAdminJustAfterMfaExports() throws Exception {
        mvc.perform(get("/export").with(as("admin", "mfa", Instant.now())))
                .andExpect(status().isOk())
                .andExpect(content().contentTypeCompatibleWith("text/csv"));
    }

    @Test
    void removingAMemberNeedsMfaToo() throws Exception {
        mvc.perform(get("/members/bob/remove").with(as("admin")))
                .andExpect(redirectedUrl("/oauth2/authorization/keycloak"));
        mvc.perform(post("/members/bob/remove").with(csrf()).with(as("admin")))
                .andExpect(flash().attribute("error", "Confirm with MFA first."));
    }

    static OidcLoginRequestPostProcessor as(String role) {
        return as(role, null, Instant.now());
    }

    static OidcLoginRequestPostProcessor as(String role, String acr, Instant authTime) {
        return oidcLogin().idToken(t -> {
            t.claim("preferred_username", "someone");
            t.claim("realm_access", Map.of("roles", List.of(role)));
            t.claim("auth_time", authTime);
            if (acr != null) t.claim("acr", acr);
        });
    }
}
