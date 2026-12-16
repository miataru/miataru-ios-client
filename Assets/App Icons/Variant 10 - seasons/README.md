# Miataru · Variante A · Version 3

Entpacke das ZIP in einen neuen Ordner. Öffne zuerst **IconComposer/Miataru.icon** in Icon Composer. Die Datei enthält das Standardmotiv. Das weiße M sollte vor dem blauen Pin stehen. Wechsle zwischen Default und Dark, bevor du vorhandene Pakete in Xcode ersetzt.

## Was geändert wurde

Alle neun Pakete verwenden für jede Ebene eine direkte Referenz auf eine SVG-Datei. Hell und Dunkel wechseln über die Sichtbarkeit der Ebenen. Die Reihenfolge aus Version 2 bleibt erhalten. Der Pin liegt unter dem M. Felder für die Interpretation unmarkierter SVG-Farben, Materialunschärfe, Lichtmodus und Mischmodus entfallen. Die Farbverläufe und Pfade der SVG-Dateien sind identisch mit Version 2.

Die genaue Ursache der gemeldeten Formatmeldung ist offen. Die SVGs, Ebenen, Dateiverweise und beide Erscheinungsbilder wurden außerhalb von Xcode geprüft. Die Vorschau zeigt die statische SVG-Darstellung. Die Prüfung mit Apples Werkzeugen auf macOS steht noch aus.

## Falls der Formatfehler erneut erscheint

- Öffne **Einzelmodi.zip** und darin **Light/Miataru.icon**. Die Pakete unter Light und Dark enthalten separat bearbeitbare PNG-Ebenen, einen einfachen Hintergrundverlauf und je ein festes Farbschema. Sie kommen ohne umschaltbare Ebenen aus. Die Hintergrundrichtung und die Materialdarstellung können von der Hauptfassung abweichen. Verwende diese Pakete als alternative Bearbeitungsgrundlage. Die Namen in Light und Dark sind gleich.
- Falls du direkt in Xcode weiterarbeiten willst, nutze **Xcode-Alternative/Miataru.xcassets**. Der Katalog enthält alle neun Icons in je zwei Darstellungen mit 1024 × 1024 Pixeln. In der dunklen Variante ist die Hintergrundfläche transparent, damit iOS seinen eigenen Hintergrund verwenden kann. Die Xcode-Fassung hat keine einzeln bearbeitbaren Ebenen.
- Binde pro Icon-Namen nur eine Quelle im App-Target ein. Vermeide insbesondere gleichnamige Einträge aus dem Asset-Katalog und den Composer-Paketen im selben Target.

## Optionaler Test auf dem Mac

Öffne im entpackten Hauptordner ein Terminal und starte

```sh
zsh Icon-Test.zsh
```

Das Skript verwendet das lokal installierte Apple-Werkzeug `ictool`. Es legt im entpackten Ordner ein neues Verzeichnis `Test-…` mit PNG-Vorschauen und `Ergebnis.txt` an. Es ändert weder dein Xcode-Projekt noch die Originaldateien und überträgt keine Daten. Falls ein Hauptpaket abgelehnt wird, entpackt es die Einzelmodi im Testordner und prüft diese ebenfalls. Es endet in diesem Fall mit Status 1, auch wenn die Einzelmodi funktionieren. Status 2 bedeutet, dass die Testumgebung unvollständig ist.

Das Skript bevorzugt eine separat installierte Version von Icon Composer. Über die Umgebungsvariable `ICTOOL` lässt sich die ausführbare Datei einer bestimmten Installation auswählen. Bei einer Fehlermeldung sind die Versionsangabe und der erste Fehlerblock in `Ergebnis.txt` hilfreich.

## Xcode

Ziehe entweder die neun Pakete unter **IconComposer** oder den einzelnen Asset-Katalog in den Projektnavigator und ordne sie dem App-Target zu. Die Einstellung **Primary App Icon Set Name** bleibt `Miataru`. Die Namen unter **Alternate App Icon Sets** stehen zusätzlich in der mitgelieferten `Miataru-Icons.xcconfig`. Bestehende Einstellungen aus Version 2 können bleiben.

| Motiv | Name in Xcode |
| --- | --- |
| Standard | Miataru |
| Frühling | Miataru-Spring |
| Sommer | Miataru-Summer |
| Herbst | Miataru-Autumn |
| Winter | Miataru-Winter |
| Weihnachten | Miataru-Christmas |
| Halloween | Miataru-Halloween |
| Neujahr | Miataru-NewYear |
| Sakura | Miataru-Sakura |

## Referenzen

- [Apple · Arbeiten mit Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)
- [Apple · App-Icons im Asset-Katalog](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)
- [Apple · Alternative App-Icons](https://developer.apple.com/documentation/xcode/configuring-your-app-to-use-alternate-app-icons)
