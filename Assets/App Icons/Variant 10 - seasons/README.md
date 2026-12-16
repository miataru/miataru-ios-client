# Miataru · Variante A

Das Standardmotiv zeigt das gefaltete weiße M vor einem blauen Standortpin. Die acht Saisonmotive lassen etwas mehr Platz für die beiden kleinen Eckmotive. Die Formen und Farbverläufe wurden nach den Entwürfen als Vektoren neu gezeichnet.

## Dateien

- **IconComposer** enthält neun eigenständige `.icon`-Pakete. Jedes Paket enthält die helle Standarddarstellung und die dunkle Variante. Pin und M liegen in eigenen Gruppen. Bei den saisonalen Motiven lassen sich die zwei kleinen Illustrationen in einer weiteren Gruppe einzeln bearbeiten. Den Hintergrundverlauf kannst du am Dokument ändern.
- **SVG/Light** und **SVG/Dark** enthalten je neun eigenständige SVG-Dateien mit einer Zeichenfläche von 1024 × 1024. Alle Formen und Verläufe sind eingebettet. Du brauchst keine Schriften oder verknüpften Bilder.
- **Miataru-Vorschau.png** zeigt die gerenderten SVGs mit einer angenäherten Homescreen-Maske. Links steht in jedem Paar die helle Fassung, rechts die dunkle.
- **Miataru-Icons.xcconfig** enthält die zwei optionalen Build-Einstellungen für das App-Target.

Die Vektordateien füllen die quadratische Arbeitsfläche bis zum Rand. Das System rundet die Ecken. In den eigenständigen SVGs sind weiche Schatten als SVG-Filter angelegt. In den `.icon`-Paketen übernimmt Icon Composer die Schatten und die Lichtkante des M. Das Ergebnis kann dadurch je nach System und Beleuchtung leicht von der Vorschau abweichen. Für Mono, Tinted und Clear gelten die automatischen Ableitungen.

## Einbau in Xcode

1. Öffne nach dem Entpacken zuerst `IconComposer/Miataru.icon` in Icon Composer. Prüfe Default, Dark und Mono in der iPhone- und iPad-Vorschau.
2. Ziehe die neun vollständigen `.icon`-Pakete aus dem Finder in den Xcode-Projektnavigator und ordne sie dem App-Target zu. Lass den Ordner `Assets` und die Datei `icon.json` jeweils im Paket.
3. Setze im App-Target **Primary App Icon Set Name** auf `Miataru`. Trage unter **Alternate App Icon Sets** die acht alternativen Namen ohne Dateiendung ein. Die beiden Werte stehen in der beiliegenden `.xcconfig`. Übernimm sie bei Bedarf in deine bestehende Konfiguration. Beachte bereits vorhandene Alternativicons und mögliche Überschreibungen auf Target-Ebene.
4. Erstelle einen Build und teste auf einem Gerät den Wechsel vom Standardicon zu einem saisonalen Icon und zurück. Beim Wechsel über `UIApplication.shared.setAlternateIconName` verwendest du den Namen aus der letzten Spalte als Zeichenkette. Für das Standardicon übergibst du den Swift-Wert `nil`.

| Motiv | Paket | Wert für den Wechsel |
| --- | --- | --- |
| Standard | `Miataru.icon` | `nil` |
| Frühling | `Miataru-Spring.icon` | `Miataru-Spring` |
| Sommer | `Miataru-Summer.icon` | `Miataru-Summer` |
| Herbst | `Miataru-Autumn.icon` | `Miataru-Autumn` |
| Winter | `Miataru-Winter.icon` | `Miataru-Winter` |
| Weihnachten | `Miataru-Christmas.icon` | `Miataru-Christmas` |
| Halloween | `Miataru-Halloween.icon` | `Miataru-Halloween` |
| Neujahr | `Miataru-NewYear.icon` | `Miataru-NewYear` |
| Sakura | `Miataru-Sakura.icon` | `Miataru-Sakura` |

## Prüfung

Alle vollständigen SVGs und Ebenendateien wurden gerendert. Die Verweise in den neun JSON-Dokumenten, die Geometrie, Farbverläufe und die Deckung der Varianten wurden miteinander abgeglichen. Der native Öffnungs- und Build-Test mit Icon Composer und Xcode auf macOS steht noch aus.

## Apple-Dokumentation

- [Icon Composer und Xcode](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)
- [Alternative App-Icons einrichten](https://developer.apple.com/documentation/xcode/configuring-your-app-to-use-alternate-app-icons)
