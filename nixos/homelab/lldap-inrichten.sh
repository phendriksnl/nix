# LLDAP inrichten (idempotent): groepen homelab_admins/homelab_users (admin zit er niet in) en alleen-lezen
# bind-gebruiker authelia. Geen wachtwoorden of tokens in argv: alles via bestanden in een privé-map.
# Omgeving: LLDAP_URL (http), LDAP_URI, BASE_DN, DOMEIN, ADMIN_WW_BESTAND, AUTHELIA_WW_BESTAND, WERKMAP.
set -euo pipefail
umask 077
w=$WERKMAP

for _ in $(seq 60); do curl -sf "$LLDAP_URL/health" >/dev/null && break; sleep 1; done

# Inloggen: wachtwoord gaat via een JSON-bestand naar curl.
jq -n --rawfile ww "$ADMIN_WW_BESTAND" '{username: "admin", password: ($ww | rtrimstr("\n"))}' > "$w/login.json"
token=$(curl -sf -H 'Content-Type: application/json' --data-binary "@$w/login.json" "$LLDAP_URL/auth/simple/login" | jq -r .token)
printf 'Authorization: Bearer %s\n' "$token" > "$w/auth.hdr"
unset token

gql() { # $1 = query, $2 = variables (json)
  jq -n --arg q "$1" --argjson v "${2:-{\}}" '{query: $q, variables: $v}' > "$w/q.json"
  curl -sf -H @"$w/auth.hdr" -H 'Content-Type: application/json' --data-binary "@$w/q.json" "$LLDAP_URL/api/graphql"
}

groepen=$(gql '{ groups { id displayName } }')
groep_id() { jq -r --arg n "$1" '.data.groups[] | select(.displayName == $n) | .id' <<<"$groepen"; }

for g in homelab_admins homelab_users; do
  if [ -z "$(groep_id "$g")" ]; then
    gql 'mutation($n: String!) { createGroup(name: $n) { id } }' "$(jq -n --arg n "$g" '{n: $n}')" >/dev/null
    echo "groep $g aangemaakt"
  fi
done
groepen=$(gql '{ groups { id displayName } }')

if ! gql '{ users { id } }' | jq -e '.data.users[] | select(.id == "authelia")' >/dev/null; then
  gql 'mutation($u: CreateUserInput!) { createUser(user: $u) { id } }' \
    "$(jq -n --arg e "authelia@$DOMEIN" '{u: {id: "authelia", email: $e, displayName: "Authelia (bind)"}}')" >/dev/null
  echo "gebruiker authelia aangemaakt"
fi
gql 'mutation($u: String!, $g: Int!) { addUserToGroup(userId: $u, groupId: $g) { ok } }' \
  "$(jq -n --argjson g "$(groep_id lldap_strict_readonly)" '{u: "authelia", g: $g}')" >/dev/null

# admin hoort niet in de homelab-groepen: zo kan admin niet via internet (Authelia) inloggen, alleen via een
# ssh-tunnel naar de LLDAP-UI. Eerste gebruiker daarom via: ssh -L 17170:127.0.0.1:17170 root@<vm>.
for g in homelab_admins homelab_users; do
  gql 'mutation($u: String!, $g: Int!) { removeUserFromGroup(userId: $u, groupId: $g) { ok } }' \
    "$(jq -n --argjson g "$(groep_id "$g")" '{u: "admin", g: $g}')" >/dev/null || true
done

# Wachtwoord zetten (elke start, zodat sops de bron blijft): bind- en nieuw wachtwoord uit bestanden.
tr -d '\n' < "$ADMIN_WW_BESTAND" > "$w/admin.ww"
tr -d '\n' < "$AUTHELIA_WW_BESTAND" > "$w/authelia.ww"
ldappasswd -x -H "$LDAP_URI" -D "uid=admin,ou=people,$BASE_DN" -y "$w/admin.ww" \
  -T "$w/authelia.ww" "uid=authelia,ou=people,$BASE_DN" >/dev/null
rm -f "$w"/*
echo "lldap ingericht"
