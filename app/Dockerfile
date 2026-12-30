# --- Étape 1 : installation des dépendances ---
FROM python:3.14-alpine AS builder

WORKDIR /build
# Environnement sans pip : il n'est pas utile à l'exécution.
RUN python -m venv --without-pip /opt/venv
# Dépendances d'abord, avec un paquet vide : cette couche reste en cache
# tant que pyproject.toml ne change pas.
COPY pyproject.toml ./
RUN mkdir -p src/snaplink && touch src/snaplink/__init__.py \
    && pip --python /opt/venv/bin/python install --no-cache-dir .
COPY src/ src/
RUN pip --python /opt/venv/bin/python install --no-cache-dir --no-deps --force-reinstall .

# --- Étape 2 : image finale ---
FROM python:3.14-alpine

ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# Applique les correctifs de sécurité Alpine et retire pip, inutile à l'exécution.
RUN apk upgrade --no-cache && pip uninstall -y --root-user-action=ignore pip

WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY alembic.ini ./
COPY migrations/ migrations/

# UID numérique : Kubernetes peut ainsi vérifier que l'utilisateur n'est pas root.
RUN adduser -D -H -u 10001 snaplink
USER 10001

EXPOSE 8000
CMD ["uvicorn", "snaplink.main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
