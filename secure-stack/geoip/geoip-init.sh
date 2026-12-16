#!/bin/sh
# GeoIP databases for the Secure Stack: DB-IP Lite (City + ASN, MaxMind-compatible .mmdb,
# CC BY 4.0 — https://db-ip.com, no licence key). Downloaded once into the geoip volume
# and refreshed when older than 35 days. Humifortis runs with GEOIP_REQUIRED=true here,
# so a missing database fails the stack instead of silently disabling geo enrichment.
set -eu

DIR=/geoip
mkdir -p "$DIR"

fresh() {
  [ -s "$1" ] && [ -n "$(find "$1" -mtime -35 2>/dev/null)" ]
}

fetch() { # $1 = city|asn
  out="$DIR/$1.mmdb"
  if fresh "$out"; then
    echo "geoip: $1 database is fresh"
    return 0
  fi
  for month in "$(date -u +%Y-%m)" "$(date -u -d "@$(( $(date -u +%s) - 32*86400 ))" +%Y-%m)"; do
    url="https://download.db-ip.com/free/dbip-$1-lite-$month.mmdb.gz"
    if wget -q -O "$out.gz" "$url"; then
      gunzip -f "$out.gz"
      echo "geoip: $1 database installed from $url"
      return 0
    fi
  done
  rm -f "$out.gz"
  echo "geoip: could not download the $1 database" >&2
  return 1
}

fetch city
fetch asn
