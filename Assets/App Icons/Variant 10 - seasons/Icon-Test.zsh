#!/bin/zsh
# Lokaler Test mit dem in Icon Composer enthaltenen ictool. Kein Zugriff aufs Xcode-Projekt.
emulate -L zsh
setopt nounset pipefail
root=${0:A:h}
tool=${ICTOOL:-}
if [[ -z "$tool" ]]; then
  dev=$(/usr/bin/xcode-select -p 2>/dev/null || true)
  for app in "/Applications/Icon Composer.app" "${dev:h}/Applications/Icon Composer.app" "/Applications/Xcode.app/Contents/Applications/Icon Composer.app" "/Applications/Xcode-beta.app/Contents/Applications/Icon Composer.app"; do
    if [[ -x "$app/Contents/Executables/ictool" ]]; then
      tool="$app/Contents/Executables/ictool"
      break
    fi
  done
fi
if [[ -z "$tool" || ! -x "$tool" ]]; then
  print -u2 'Kein ictool gefunden. Lege bei einem abweichenden Installationsort die Variable ICTOOL auf den vollständigen Pfad zum Programm fest.'
  exit 2
fi
report=$(mktemp -d "$root/Test-XXXXXX") || exit 2
log="$report/Ergebnis.txt"
print -r -- "Ausgabe: $report"
"$tool" --version >"$log" 2>&1 || print -r -- 'Versionsabfrage nicht verfügbar' >>"$log"
function test_miataru_icon {
  local package="$1" appearance="$2" stem="$3" output
  output="$report/$stem.png"
  print -r -- "Test $stem" >>"$log"
  if "$tool" "$package" --export-image --output-file "$output" --platform iOS --rendition "$appearance" --width 1024 --height 1024 --scale 1 >>"$log" 2>&1 && [[ -s "$output" ]]; then
    print -r -- "OK   $stem" | tee -a "$log"
    return 0
  fi
  print -r -- "FEHLER   $stem" | tee -a "$log"
  return 1
}
typeset -a packages
packages=("$root"/IconComposer/*.icon(N/))
if (( ${#packages} != 9 )); then
  print -u2 'Es werden neun Pakete im Ordner IconComposer neben dem Skript benötigt. Entpacke zuerst das gesamte Archiv.'
  exit 2
fi
failures=0
for package in "${packages[@]}"; do
  for mode in Default Dark; do
    test_miataru_icon "$package" "$mode" "${package:t:r}-$mode" || (( failures+=1 ))
  done
done
if (( failures == 0 )); then
  print -r -- 'Alle 18 Ansichten wurden mit ictool gerendert. Die PNGs zeigen das Ergebnis auf diesem Mac.' | tee -a "$log"
  exit 0
fi
print -r -- "$failures fehlgeschlagene Ansichten. Prüfe zusätzlich die Pakete mit einzelnen Erscheinungsbildern." | tee -a "$log"
if ! unzip -oq "$root/Einzelmodi.zip" -d "$report" >>"$log" 2>&1; then
  print -u2 'Einzelmodi.zip konnte nicht entpackt werden.'
  exit 2
fi
fallback=0
for mode in Light Dark; do
  for package in "${packages[@]}"; do
    test_miataru_icon "$report/Einzelmodi/$mode/${package:t}" Default "Einzeln-${package:t:r}-$mode" || (( fallback+=1 ))
  done
done
print -r -- "Fehler unter den 18 Einzelmodi: $fallback. Das Prüfprotokoll steht in Ergebnis.txt." | tee -a "$log"
exit 1
