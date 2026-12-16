package com.example.taskboard;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpSession;
import java.time.Duration;
import java.time.Instant;
import org.springframework.security.oauth2.client.web.OAuth2AuthorizationRequestResolver;
import org.springframework.security.oauth2.core.endpoint.OAuth2AuthorizationRequest;
import org.springframework.security.oauth2.core.oidc.user.OidcUser;
import org.springframework.security.web.authentication.AuthenticationSuccessHandler;
import org.springframework.security.web.authentication.SavedRequestAwareAuthenticationSuccessHandler;

/**
 * Asking for MFA again before a sensitive action (OIDC {@code acr_values} and {@code max_age}, RFC 9470). Taskboard only asks
 * Keycloak for a level and checks what the ID token says was done; Keycloak's login flow, with the Humifortis connector,
 * decides which factor reaches the level.
 *
 * <p>The level is the realm's {@code acr.loa.map}: {@code mfa} is level 2. A sensitive action needs an ID token whose
 * {@code acr} is {@code mfa} and whose {@code auth_time} is at most {@link #FRESH} old.</p>
 */
public final class StepUp {

    /** The acr value Taskboard asks for, as the realm names it. */
    public static final String LEVEL = "mfa";
    /** How long a step-up covers sensitive actions. */
    public static final Duration FRESH = Duration.ofMinutes(5);

    static final String RETURN_TO = "taskboard.stepup.return";
    static final String ASKED = "taskboard.stepup.asked";

    private StepUp() {}

    /** Whether the signed-in user may do a sensitive action now. */
    public static boolean satisfied(OidcUser user, Instant now) {
        if (user == null || !LEVEL.equals(user.getIdToken().getClaimAsString("acr"))) return false;
        Instant authTime = user.getIdToken().getAuthenticatedAt();
        return authTime != null && !authTime.isBefore(now.minus(FRESH));
    }

    /**
     * Where to send the user who is not stepped up: to Keycloak, once. A second time in a row means the step-up did not reach
     * the level (refused, or no factor): the page says so instead of sending the user round again.
     */
    public static String require(HttpSession session, String returnTo) {
        if (session.getAttribute(ASKED) != null) {
            session.removeAttribute(ASKED);
            return null;
        }
        session.setAttribute(RETURN_TO, returnTo);
        session.setAttribute(ASKED, Boolean.TRUE);
        return "/oauth2/authorization/keycloak";
    }

    /** Adds acr_values and max_age=0 to the authorization request that follows {@link #require}. */
    public static OAuth2AuthorizationRequestResolver resolver(OAuth2AuthorizationRequestResolver delegate) {
        return new OAuth2AuthorizationRequestResolver() {
            @Override
            public OAuth2AuthorizationRequest resolve(HttpServletRequest request) {
                return withLevel(request, delegate.resolve(request));
            }

            @Override
            public OAuth2AuthorizationRequest resolve(HttpServletRequest request, String registrationId) {
                return withLevel(request, delegate.resolve(request, registrationId));
            }
        };
    }

    private static OAuth2AuthorizationRequest withLevel(HttpServletRequest request, OAuth2AuthorizationRequest req) {
        HttpSession session = request.getSession(false);
        if (req == null || session == null || session.getAttribute(RETURN_TO) == null) return req;
        return OAuth2AuthorizationRequest.from(req)
                .additionalParameters(p -> {
                    p.put("acr_values", LEVEL);
                    p.put("max_age", "0");
                })
                .build();
    }

    /** After the step-up, back to the action that asked for it; any other sign-in goes where Spring sends it. */
    public static AuthenticationSuccessHandler successHandler() {
        SavedRequestAwareAuthenticationSuccessHandler normal = new SavedRequestAwareAuthenticationSuccessHandler();
        return (request, response, authentication) -> {
            HttpSession session = request.getSession(false);
            Object back = session == null ? null : session.getAttribute(RETURN_TO);
            if (back instanceof String path && path.startsWith("/") && !path.startsWith("//")) {
                session.removeAttribute(RETURN_TO);
                response.sendRedirect(path);
                return;
            }
            normal.onAuthenticationSuccess(request, response, authentication);
        };
    }
}
