package com.example.taskboard;

import java.util.Collection;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.oauth2.core.oidc.user.OidcUserAuthority;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;

/**
 * Keycloak's realm roles, read from the token's {@code realm_access.roles} claim, as Spring roles: {@code admin} becomes
 * {@code ROLE_admin}. Taskboard keeps no role of its own: change a role in Keycloak and the next token carries it.
 */
public final class KeycloakRoles {

    private KeycloakRoles() {}

    /** The roles a token's claims carry. */
    public static Set<String> of(Map<String, Object> claims) {
        if (!(claims.get("realm_access") instanceof Map<?, ?> access)) return Set.of();
        if (!(access.get("roles") instanceof List<?> roles)) return Set.of();
        Set<String> out = new HashSet<>();
        for (Object r : roles) if (r instanceof String s) out.add(s);
        return out;
    }

    static List<GrantedAuthority> authorities(Map<String, Object> claims) {
        return of(claims).stream().<GrantedAuthority>map(r -> new SimpleGrantedAuthority("ROLE_" + r)).toList();
    }

    /** API calls: the access token's roles. */
    public static JwtAuthenticationToken jwt(Jwt jwt) {
        return new JwtAuthenticationToken(jwt, authorities(jwt.getClaims()), jwt.getClaimAsString("preferred_username"));
    }

    /** Pages: the ID token's roles, added to what Spring already granted. */
    public static Collection<GrantedAuthority> mapOidc(Collection<? extends GrantedAuthority> granted) {
        Set<GrantedAuthority> out = new HashSet<>(granted);
        for (GrantedAuthority a : granted) {
            if (a instanceof OidcUserAuthority oidc) out.addAll(authorities(oidc.getIdToken().getClaims()));
        }
        return out;
    }
}
