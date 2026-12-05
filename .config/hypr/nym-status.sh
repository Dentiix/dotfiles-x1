#!/usr/bin/env bash

exec 2>/dev/null

send_status() {
  printf '%s\n' "$1" || exit 0
}

gateway_info() {
  local id="$1"

  nym-vpnc gateway list wg 2>/dev/null |
    awk -F'|' -v id="$id" '
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }

        trim($1) == id {
            # Location is always the fifth column
            # from the right.
            location = trim($(NF - 4))

            # Gateway name can contain any number of | characters.
            name = trim($2)

            for (i = 3; i <= NF - 5; i++) {
                name = name " | " trim($i)
            }

            # Remove technical location identifiers such as NL-20,
            # if they appear as the last name component.
            sub(/[[:space:]]*\|[[:space:]]*[A-Z][A-Z]-[0-9]+$/, "", name)

            printf "%s — %s", name, location
            found=1
            exit
        }

        END {
            if (!found)
                printf "Gateway not found"
        }
    '
}

send_disconnected() {
  send_status '{"text":"\ue631","class":"disconnected","tooltip":"NymVPN: Disconnected"}'
}

send_status '{"text":"\ue631","class":"disconnected","tooltip":"NymVPN: Checking status"}'

while true; do

  while IFS= read -r line; do

    case "$line" in

    "State: Connected"*)
      data=$(printf '%s\n' "$line" | sed -E \
        's/.* to ([0-9.]+):[0-9]+ \[([^]]+)\] → ([0-9.]+):[0-9]+ \[([^]]+)\].*/\1|\2|\3|\4/')

      if [[ "$data" == *"|"* ]]; then
        IFS='|' read -r entry_ip entry_key exit_ip exit_key <<<"$data"

        entry_info=$(gateway_info "$entry_key")
        exit_info=$(gateway_info "$exit_key")

        tooltip=$(printf 'NymVPN: Connected\n\nEntry Node:\n%s\n%s\n\nExit Node:\n%s\n%s' \
          "$entry_info" "$entry_ip" "$exit_info" "$exit_ip")

        json=$(jq -cn \
          --arg tooltip "$tooltip" \
          '{text:"\ue631",class:"connected",tooltip:$tooltip}')

        send_status "$json"
      else
        send_status '{"text":"\ue631","class":"connected","tooltip":"NymVPN: Connected"}'
      fi
      ;;

    "State: Connecting"*)
      send_status '{"text":"\ue631","class":"connecting","tooltip":"NymVPN: Connecting"}'
      ;;

    "State: Disconnecting"*)
      send_status '{"text":"\ue631","class":"connecting","tooltip":"NymVPN: Disconnecting"}'
      ;;

    "State: Disconnected"*)
      send_disconnected
      ;;

    esac

  done < <(nym-vpnc status --listen 2>/dev/null)

  sleep 2

done
