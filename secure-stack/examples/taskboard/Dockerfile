# Taskboard's published image (ghcr.io/humifortis/humifortis-labs/secure-stack-taskboard). You never need to build it to run
# the Secure Stack; this file is how the release workflow builds it, and how you can build your own copy:
#   docker build -t taskboard examples/taskboard
# the jar is the same on every platform: built once, on the builder's own platform
FROM --platform=$BUILDPLATFORM maven:3.9.16-eclipse-temurin-21 AS build
WORKDIR /src
COPY pom.xml .
RUN mvn -B -q dependency:go-offline
COPY src ./src
RUN mvn -B -q package

FROM eclipse-temurin:21-jre-alpine
RUN addgroup -S taskboard && adduser -S -G taskboard taskboard
WORKDIR /app
COPY --from=build /src/target/taskboard.jar /app/taskboard.jar
USER taskboard
EXPOSE 8080
ENTRYPOINT ["java", "-XX:MaxRAMPercentage=75", "-jar", "/app/taskboard.jar"]
