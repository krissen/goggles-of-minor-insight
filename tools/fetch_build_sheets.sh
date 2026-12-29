#!/bin/sh
# Downloads the community's build spreadsheets, listed on issue #25, as xlsx into local/builds/sheets.
# The files are other people's work and stay out of the repository; what the app may use from them is asked of their authors first.
# Usage: tools/fetch_build_sheets.sh
# shellcheck source=/dev/null
. "$(dirname "$0")/usage.sh"
set -eu
out="$(dirname "$0")/../local/builds/sheets"
out=$("$(dirname "$0")/guard_write.sh" "$out")
mkdir -p "$out"
while read -r name id; do
    file=$("$(dirname "$0")/guard_write.sh" "$out/$name.xlsx")
    curl -fsSL -o "$file" "https://docs.google.com/spreadsheets/d/$id/export?format=xlsx" && echo "$name: $(wc -c < "$file") bytes" || echo "$name: not fetched"
done <<LIST
deity 1dNVWNztmjKzch-B40lv8Xcvj8vrCd5r0Nv9PRMDC5m8
heretic 1unU5LcivK_lO-y5xB8U6rWd2JxbuS99zdKEYNQLp7Us
realmshifter 115Ve76FNq6fys8X8kb2dR6K3yyEXv04YJo0yAoob_uY
beowulf 1jOGIgXc_Igh71Dm6d1QLaFj3TlM3nM-xQO3kUt5vsTo
misc 1H1Fa-J8DgF-5rkupEbOW90cREhmr6xukn_jGstjEfmo
celestial-augments 1BnHxx296CffFXCMD-BIpx0WmAXe6TPFpMPtRpwpD5_A
LIST
