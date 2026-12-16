# Humifortis labs

Reproducible labs for Humifortis integrations. Each lab runs on your machine with Docker only: published images, a
published connector, synthetic test data, and a guide you can follow step by step without contacting anyone.

| Lab | What you do |
|---|---|
| [Keycloak discovery](keycloak-discovery/) | Connect a Keycloak realm to Humifortis and see every identity, the privileged ones, and those without an owner |
| [Secure Stack](secure-stack/) | Run Keycloak with Humifortis built in, log your app's users in through it, and see their accounts protected against attacks |

## Before you start

- Docker Desktop or Docker Engine with Docker Compose v2
- A web browser and internet access
- Git is optional: every lab is also a ZIP on its release

Every lab is versioned on its own: its releases are tagged `<lab>/v<version>`, for example `keycloak-discovery/v1.0.0`.

## About Humifortis

Humifortis is identity security for human, machine and AI identities: it shows who holds access across your identity
systems, and assures each session continuously, from sign-in to sign-out: when the risk changes, it can ask for a step-up
or end the session. See [humifortis.com](https://humifortis.com).

All data in these labs is synthetic. The lab credentials are for the lab only: never reuse them.

Licensed under the Apache License 2.0.
