package com.example.app;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import org.springframework.core.convert.converter.Converter;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.oauth2.jwt.Jwt;

/**
 * Keycloak puts a user's realm roles in the token's {@code realm_access.roles} claim. Spring does not read it by itself: this
 * converter turns each role into a Spring role ({@code admin} becomes {@code ROLE_admin}), so {@code hasRole("admin")} works.
 * Your app keeps no role of its own: change a role in Keycloak and the next token carries it.
 */
public final class KeycloakRealmRoles implements Converter<Jwt, Collection<GrantedAuthority>> {

    @Override
    public Collection<GrantedAuthority> convert(Jwt jwt) {
        return of(jwt.getClaims());
    }

    /** The roles in a set of claims: an access token's, or an ID token's when the realm adds them there too. */
    public static List<GrantedAuthority> of(Map<String, Object> claims) {
        if (!(claims.get("realm_access") instanceof Map<?, ?> access)) return List.of();
        if (!(access.get("roles") instanceof List<?> roles)) return List.of();
        return roles.stream()
                .filter(String.class::isInstance)
                .<GrantedAuthority>map(r -> new SimpleGrantedAuthority("ROLE_" + r))
                .toList();
    }
}
