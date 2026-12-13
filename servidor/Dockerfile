# Imagen del servidor de GLP Control. Se construye desde la raíz del repositorio
# (necesita paquetes/glp_dominio):  docker build -f servidor/Dockerfile .
FROM dart:stable AS build
WORKDIR /src
COPY paquetes/glp_dominio paquetes/glp_dominio
COPY servidor/pubspec.* servidor/
WORKDIR /src/servidor
RUN dart pub get
COPY servidor/ .
RUN mkdir -p /out && dart pub get --offline && dart compile exe bin/servidor.dart -o /out/servidor && dart compile exe bin/sembrar.dart -o /out/sembrar

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=build /out/ /app/
COPY servidor/migraciones /app/migraciones
WORKDIR /app
ENV MIGRACIONES=/app/migraciones PORT=8080
EXPOSE 8080
CMD ["/app/servidor"]
