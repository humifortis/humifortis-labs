package com.example.taskboard;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Where Taskboard and Keycloak are. Keycloak has two addresses: the one the browser uses (the login page, and the issuer
 * written in every token) and the one Taskboard's server uses on the stack's private network. An app that reaches Keycloak
 * at its public address needs only the first (CONNECT-YOUR-APP.md).
 */
@ConfigurationProperties("taskboard")
public record TaskboardProperties(String appUrl, Keycloak keycloak) {

    public record Keycloak(String publicUrl, String internalUrl, String realm, String clientId, String clientSecret) {

        /** The issuer of the realm's tokens: Keycloak's public address. */
        public String issuer() {
            return publicUrl + "/realms/" + realm;
        }

        /** The realm's endpoints, on Keycloak's private address. */
        public String internal(String path) {
            return internalUrl + "/realms/" + realm + "/protocol/openid-connect/" + path;
        }
    }
}
