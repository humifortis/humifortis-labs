# Spring Boot: the pattern to copy

Two files and one class. They are the pieces of [Taskboard](../taskboard/) that any Spring Boot app needs to log its users in
with Secure Stack's Keycloak, check the tokens on its API, and read Keycloak's roles. Nothing here talks to Humifortis.

| File | What it does |
|---|---|
| [`application.yml`](src/main/resources/application.yml) | login (OIDC) for pages, token checks for the API: configuration only |
| [`KeycloakRealmRoles.java`](src/main/java/com/example/app/KeycloakRealmRoles.java) | Keycloak's realm roles as Spring roles: `admin` becomes `ROLE_admin` |
| [`SecurityConfig.java`](src/main/java/com/example/app/SecurityConfig.java) | which pages and API calls need which role |

Dependencies (Spring Boot 4): `spring-boot-starter-webmvc`, `spring-boot-starter-security-oauth2-client` (pages) and
`spring-boot-starter-security-oauth2-resource-server` (API). The client in Keycloak, and asking for MFA again before a sensitive
action: [CONNECT-YOUR-APP.md](../../CONNECT-YOUR-APP.md).
