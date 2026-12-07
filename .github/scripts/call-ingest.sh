#!/usr/bin/env bash
# Appelle un endpoint d'ingestion de l'API avec quelques nouvelles tentatives,
# limitées aux échecs qui surviennent AVANT que l'API ait commencé à traiter :
#   - curl 6 ou 7 : nom d'hôte non résolu / connexion impossible (panne DNS
#                   passagère du runner, constatée le 25 novembre 2026) ;
#   - HTTP 502, 503, 504 : le proxy (Traefik) n'a pas pu joindre l'API, mais
#                   seulement si la réponse arrive en moins de 30 s — après une
#                   longue attente, l'ingestion a démarré, on ne la relance pas.
# Une erreur HTTP 500 de l'application (l'ingestion a démarré puis planté), un
# 4xx ou un dépassement de --max-time (curl 28) ne sont JAMAIS rejoués : on ne
# relance pas une ingestion de 20 minutes qui a peut-être abouti.
#
# En cas d'erreur HTTP, le corps de la réponse (champ « detail » de l'API : la
# cause de l'échec) est affiché dans le journal au lieu d'être jeté.
#
# Usage : INGEST_TOKEN=... call-ingest.sh <url> [max-time-secondes]
# Variables : RETRY_DELAY (secondes entre deux tentatives, 60 par défaut).
set -u

url="${1:?usage: call-ingest.sh <url> [max-time]}"
max_time="${2:-}"
delay="${RETRY_DELAY:-60}"
attempts=3
body_file="$(mktemp)"
trap 'rm -f "$body_file"' EXIT

for attempt in $(seq 1 "$attempts"); do
  start=$SECONDS
  args=(-sS -o "$body_file" -w '%{http_code}' -X POST "$url" -H "x-ingest-token: ${INGEST_TOKEN:?INGEST_TOKEN manquant}")
  if [ -n "$max_time" ]; then args+=(--max-time "$max_time"); fi

  http_code="$(curl "${args[@]}")"
  code=$?
  elapsed=$((SECONDS - start))

  if [ "$code" -eq 0 ] && [ "${http_code:0:1}" = "2" ]; then
    cat "$body_file"; echo
    exit 0
  fi

  echo "Échec (curl $code, HTTP ${http_code:-000}, après ${elapsed}s, tentative $attempt/$attempts)" >&2
  if [ -s "$body_file" ]; then
    echo "Réponse de l'API : $(head -c 2000 "$body_file")" >&2
  fi

  transient=false
  if [ "$code" -eq 6 ] || [ "$code" -eq 7 ]; then transient=true; fi
  if [ "$code" -eq 0 ] && [ "$elapsed" -lt 30 ]; then
    case "$http_code" in 502|503|504) transient=true ;; esac
  fi

  if [ "$transient" = true ] && [ "$attempt" -lt "$attempts" ]; then
    echo "Échec transitoire : tentative $((attempt + 1))/$attempts dans ${delay}s" >&2
    sleep "$delay"
    continue
  fi

  # Code de sortie : celui de curl s'il a échoué, sinon 22 (erreur HTTP),
  # comme l'ancien « curl -f ».
  if [ "$code" -ne 0 ]; then exit "$code"; fi
  exit 22
done
