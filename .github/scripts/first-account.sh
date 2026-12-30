#!/bin/sh
# Creates the administrator of a new server through its web page.
# usage: first-account.sh SERVER EMAIL PASSWORD
set -eu
jar=$(mktemp)
token=$(curl -fsS -c "$jar" -b "$jar" "$1/setup" | grep -o 'name="_token" value="[^"]*"' | head -1 | cut -d'"' -f4)
curl -fsS -c "$jar" -b "$jar" -o /dev/null -w '%{redirect_url}\n' \
  --data-urlencode "_token=$token" --data-urlencode name=Test --data-urlencode "email=$2" \
  --data-urlencode "password=$3" --data-urlencode "password_confirmation=$3" "$1/setup" | grep -q '/account$'
