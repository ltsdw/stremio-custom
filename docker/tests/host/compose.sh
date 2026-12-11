# host-side: the compose file set must resolve without errors.

"${COMPOSE[@]}" config --quiet
pass "docker compose configuration"
