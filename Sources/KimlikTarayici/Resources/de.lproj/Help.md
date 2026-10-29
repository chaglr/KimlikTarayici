# Beam Scan – Hilfe

Beam Scan scannt Ausweiskarten, Reisepässe, alte Fotos und mehrseitige Dokumente mit einem AirScan-Scanner (eSCL) im Netzwerk. Karten werden automatisch erkannt, gerade ausgerichtet und in Originalgröße als A4-PDF gespeichert oder gedruckt. Alles wird auf Ihrem Mac verarbeitet; es werden keine Daten nach außen gesendet.

## Erste Schritte

- Mac und Scanner müssen im selben Netzwerk sein. Die meisten netzwerkfähigen Modelle von Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh und Lexmark unterstützen AirScan.
- Beim ersten Start fragt macOS nach Zugriff auf das **Lokale Netzwerk**. Wählen Sie **Erlauben**. Sie können den Zugriff später unter Systemeinstellungen › Datenschutz & Sicherheit › Lokales Netzwerk aktivieren.
- Der Scanner wird automatisch gefunden. Sein Name und Status erscheinen oben links. Falls er nicht gefunden wird, wählen Sie unter Einstellungen › Scanner › Gerät die Option **Per IP-Adresse …**. Ohne Portangabe werden die üblichen Ports (80, 443, 8080) versucht. Für eine verschlüsselte Verbindung stellen Sie der Adresse `https://` voran.

### Auf dem iPhone

- Erlauben Sie den Zugriff auf das **Lokale Netzwerk**, wenn danach gefragt wird. Sie können ihn später unter Einstellungen › Datenschutz & Sicherheit › Lokales Netzwerk aktivieren.
- **Einstellungen** und **Beam-Scan-Hilfe** finden Sie im Menü **Mehr** oben rechts, zusammen mit **Teilen…**. Die Sprache der App wird in der App „Einstellungen“ auf der Seite von Beam Scan gewählt.
- Wechseln Sie den Typ mit den Tabs oben oder durch Wischen über die Bildschirmmitte. Die Tastaturkurzbefehle in dieser Hilfe gelten für den Mac.
- Erkennung und PDF-Erstellung laufen auf dem iPhone. Verlassen Sie die App während eines Scans, wird der Scan abgebrochen; scannen Sie nach der Rückkehr erneut.

### Demo-Scanner

Kein Scanner zur Hand? Wählen Sie im Scannerbereich **Demo-Scanner** als Gerät. Er liefert in die App eingebaute Beispielkarten, sodass sich jeder Schritt ohne Hardware ausprobieren lässt. Wurde nach etwa zehn Sekunden kein Scanner gefunden, erscheint **Demo-Scanner ausprobieren** im Scannerbereich und auf dem leeren Bildschirm.

## Scanmodi

Die Modi wählen Sie in der oberen Leiste oder im Menü **Scannen**.

### Einzeln (⌘1)

Scannt Karten einzeln mit schrittweiser Anleitung.

1. Legen Sie die Karte mit 3–5 mm Abstand zu den Rändern auf das Glas.
2. Klicken Sie auf **Nächste scannen** (⌘T). Zunächst wird die Karte in einer schnellen Vorschau erkannt, dann wird nur ihr Bereich mit der gewählten Auflösung gescannt.
3. Hat die Karte eine Rückseite, drehen Sie sie um und drücken Sie erneut ⌘T.
4. Fügen Sie mit **Neue Karte** (⌘N) die nächste Karte hinzu.

Werden mehrere Karten auf dem Glas erkannt, schlägt die App den Modus **Mehrere** vor.

### Mehrere (⌘2)

Scannt mehrere Karten in einem Durchgang.

1. Legen Sie die Karten mit mindestens 1 cm Abstand zueinander auf das Glas und klicken Sie auf **Vorderseiten scannen**.
2. Drehen Sie Karten mit Rückseiten an derselben Stelle um und klicken Sie auf **Rückseiten scannen**. Die Rückseiten werden anhand ihrer Position auf dem Glas den Vorderseiten zugeordnet.
3. Wählen Sie die Speicherart: **Ein PDF** (alle Karten auf A4-Seiten) oder **Einzelne Seiten** (eine Datei pro Karte). Mit **Wie sichern?** können Sie dies später ändern.

### Fotos (⌘3)

Zum Archivieren alter Fotos mit der höchsten Auflösung (bei diesem Scanner 1200 dpi).

1. Legen Sie ein oder mehrere Fotos mit Abstand zueinander auf das Glas.
2. Klicken Sie auf **Fotos scannen**. Jedes Foto wird in der Vorschau erkannt und anschließend einzeln in Farbe im Fotomodus gescannt.
3. Fotos werden automatisch gerade ausgerichtet und zugeschnitten. Bei Bedarf können Sie sie um 90° drehen oder aus der Liste entfernen.
4. Wählen Sie mit **Fotos sichern …** einen Ordner. Jedes Foto wird unter dem Namen `Photo_Datum_n` in voller Auflösung als JPEG (95 % Qualität) oder TIFF gespeichert. Vorhandene Dateien im Ordner werden nicht überschrieben.

Wird kein Foto gefunden, wird das gesamte Glas mit 600 dpi gescannt. Scans mit hoher Auflösung können mehrere Minuten dauern.

### Dokumente (⌘4)

Scannt mehrseitige A4-Dokumente mit Scannern, die einen automatischen Dokumenteneinzug (ADF) haben.

1. Legen Sie das Papier mit der zu scannenden Seite nach oben in den Einzug und klicken Sie auf **Dokumente scannen**.
2. Sie können Seiten umsortieren, drehen oder löschen. Mit **Seiten hinzufügen** starten Sie einen weiteren Einzugdurchgang; mit **Seite vom Glas scannen** fügen Sie eine einzelne Seite vom Glas hinzu.
3. **PDF speichern** fasst alle Seiten in Originalgröße in einem PDF zusammen.

Die App meldet einen leeren Einzug, Papierstau oder eine offene Einzugabdeckung. Ausweiskarten dürfen nicht durch den Einzug geführt werden; scannen Sie sie auf dem Glas.

## Karten und Zuschneiden

- Karten werden automatisch gerade ausgerichtet, auch wenn sie etwas schräg auf dem Glas liegen. Liegen sie auf dem Kopf, werden sie anhand des Textes gedreht.
- Die Liste links zeigt den Namen, den Dokumenttyp und die gescannten Seiten jeder Karte. Mit einem Rechtsklick können Sie den Typ ändern oder die Karte entfernen.
- Mit ⌘+ / ⌘− zoomen Sie; mit ⌘0 passen Sie das Bild ein oder zeigen es in Originalgröße an.
- Zum manuellen Zuschneiden halten Sie ⌥ gedrückt und ziehen über die Karte. Der Zuschnitt lässt sich auch mit der Tastatur und VoiceOver anpassen. Return wendet ihn an, Escape bricht ab. Der manuell zugeschnittene Bereich gilt als Karte; die Druckgröße wird entsprechend berechnet.
- Mit **Drehen** können Sie jede Seite einzeln um 90° drehen.
- Zum Zoomen ziehen Sie zwei Finger auseinander oder scrollen mit gedrückter ⌘-Taste. Ein Doppelklick vergrößert das Bild.

## Dokumenterkennung (Apple Intelligence)

Die App erkennt jede Karte auf Ihrem Mac; es wird nichts nach außen gesendet.

- Die maschinenlesbaren Zonen (MRZ) von Reisepässen, Ausweiskarten und Aufenthaltstiteln werden gelesen. Die Formate TD1, TD2 und TD3 sowie lange Dokumentnummern werden unterstützt. Prüfziffern werden überprüft.
- Fehlt eine MRZ (etwa bei einem Führerschein), schätzt das Sprachmodell auf dem Gerät bei aktiviertem Apple Intelligence den Dokumenttyp und das Land.
- Neben jeder Karte erscheint der Dokumenttyp. Beim Speichern wird ein Dateiname wie **2026-10-09_Personalausweis** vorgeschlagen. Sie können ihn im Speicherdialog ändern.
- Bei mehreren Karten erscheint eine Warnung, wenn eine Rückseite als anderer Dokumenttyp als ihre Vorderseite erkannt wird.
- Erkannter Text wird nicht gespeichert. Nur Dokumenttyp und Land bleiben im Arbeitsspeicher, solange die App geöffnet ist.

## Apple Intelligence

Unter Einstellungen › **Intelligenz** zeigt die Verfügbarkeitszeile, ob Apple Intelligence bereit, in den Systemeinstellungen ausgeschaltet, auf diesem Mac nicht verfügbar oder das Modell noch im Download ist. Ist es ausgeschaltet, öffnet **Systemeinstellungen öffnen** die Systemeinstellungen.

- **Dokumente erkennen:** Erkennt Dokumenttypen und prüft zusammengehörige Seiten mit OCR und Regeln auf dem Gerät. Beim Ausschalten werden auch Modellnutzung, Dateinamenvorschläge, automatische Vorlagen und Ablaufwarnungen gestoppt.
- **Apple Intelligence verwenden:** Prüft zuerst MRZ- und Dokumenttitelregeln. Nur wenn diese den Typ nicht bestimmen können, wird das Modell auf dem Gerät mit einem Zeitlimit von 4 Sekunden verwendet. Bei ausgeschalteter Dokumenterkennung ist dieser Schalter deaktiviert.
- **Dateinamen vorschlagen:** Schlägt anhand des erkannten Typs mit Regeln auf dem Gerät Dateinamen vor.
- **Vorlagen automatisch auswählen:** Legt mit Regeln auf dem Gerät eine passende Vorlage fest, bis Sie selbst eine wählen.
- **Vor abgelaufenen Dokumenten warnen:** Prüft das Ablaufdatum aus der MRZ mit Regeln auf dem Gerät und warnt bei abgelaufenen Dokumenten.

Alle fünf Schalter sind standardmäßig eingeschaltet. Alles bleibt auf diesem Mac; erkannter Text wird nie gespeichert.

## Seiten- und Speichereinstellungen

Das rechte Panel (⌥⌘I) zeigt die A4-Vorschau und die Ausgabeeinstellungen.

- **Anordnung:** Automatisch (nach Größe), Untereinander (zwei Spalten) oder Nebeneinander (Rückseite rechts). Untereinander passen vier Karten mit Vorder- und Rückseite auf eine A4-Seite.
- **Größe:** Originalgröße (gescannt) oder Ausweiskarte (85,6 mm). Mit der zweiten Option wird die Karte immer in ihrer offiziellen Größe gedruckt.
- **Überzählige:** Auf nächster Seite fortsetzen oder Verkleinern (eine Seite).
- **Datei:** PDF-Größenlimit: 1, 2 oder 5 MB oder Unbegrenzt (höchste Qualität). Praktisch für E-Mails oder Webformulare.
- **Als PDF sichern …** (⌘S) und **Drucken …** (⌘P) verwenden immer 100 % Maßstab. Die gedruckte Karte sollte 85,6 mm lang sein.

## Einstellungen (⌘,)

- **Allgemein:** Sprache der App (Türkisch, Englisch, Deutsch, Französisch, Spanisch, Italienisch, Niederländisch, Polnisch). Änderungen gelten nach einem Neustart.
- **Scanner:**
  - Geräteauswahl und IP-Adresse.
  - Auflösung und Farbe.
  - **Scanmodus:** Automatisch, Foto oder Text und Grafik. Der Fotomodus erhält das Porträt und die Farben möglichst originalgetreu.
  - **Helligkeit** und **Kontrast**, sofern vom Scanner unterstützt, sowie eine Taste zum Zurücksetzen.
- **Ausgabe:** Die oben beschriebenen Seiten- und Dateieinstellungen.
- **Vorlagen:** Vordefinierte Dokumenttypen für das gewählte **Dokumentland** (etwa Personalausweis, Reisepass, Führerschein, Aufenthaltstitel, Gesundheitskarte, Schwerbehindertenausweis) und eigene Vorlagen. Eine Vorlage legt fest, ob das Dokument eine Rückseite hat. Vor dem Löschen eigener Vorlagen wird eine Bestätigung verlangt.

## Scannerstatus

Die obere Leiste zeigt den Scannerstatus: Bereit, Beschäftigt, Nicht erreichbar oder Problem. Klicken Sie auf den Status, um Details zu öffnen.

- Tinten- oder Tonerfüllstände.
- Ruhezustand. Ein schlafender Scanner wacht beim Start eines Scans auf.
- Zustände, die Aufmerksamkeit erfordern: wenig Tinte, fehlende Patrone, kein Papier oder Papierstau, offene Einzugabdeckung und Ähnliches.
- Energieeinstellungen bei HP-Druckern. Die App zeigt an, wenn sich der Drucker nach einer gewissen Leerlaufzeit ausschaltet. Stellen Sie Auto-Off auf der Einstellungsseite des Druckers auf **Never**, damit der Scanner erreichbar bleibt.
- **Webseite öffnen** öffnet die Einstellungsseite des Scanners.

Ist der gespeicherte Scanner im Ruhezustand oder ausgeschaltet, bleibt er als **Gespeicherter Scanner (offline)** in der Liste. Sobald er wieder eingeschaltet ist, verbindet sich die App automatisch. Wird er nach mindestens 30 Sekunden Nichterreichbarkeit wieder bereit, meldet die App dies in der Statuszeile und bei Betrieb im Hintergrund auch per macOS-Mitteilung.

## Tastaturkurzbefehle

| Kurzbefehl | Aktion |
|---|---|
| ⌘T | Nächsten Scan starten |
| ⌘. | Scan abbrechen |
| ⌘N | Neue Karte |
| ⌘S | Als PDF speichern |
| ⌘P | Drucken |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Einzeln / Mehrere / Fotos / Dokumente |
| ⌥⌘I | Vorschaupanel ein-/ausblenden |
| ⌘+ / ⌘− / ⌘0 | Vergrößern / Verkleinern / Einpassen |
| ⌘, | Einstellungen |

## Datenschutz und Sicherheit

- Scannen, Erkennung und PDF-Erstellung erfolgen vollständig auf Ihrem Mac. Die App sendet keine Daten ins Internet.
- Temporäre Dateien liegen in einem app-eigenen Ordner und werden automatisch bereinigt.
- Vor der Verwendung wird die Adresse des gespeicherten Scanners anhand seiner Geräteidentität (UUID und Modell) überprüft. Kein anderes Gerät im Netzwerk kann seinen Platz einnehmen.
- Bei verschlüsselten Scannern (HTTPS) wird das Zertifikat bei der ersten Verbindung gespeichert. Ändert es sich später, wird die Verbindung abgelehnt.

## Fehlerbehebung

- **"Nicht erreichbar":** Der Scanner könnte ausgeschaltet oder im Ruhezustand sein (drücken Sie die Einschalttaste), oder die WLAN-Verbindung könnte unterbrochen sein. Prüfen Sie den Zugriff auf das lokale Netzwerk.
- **Keine Karte gefunden:** Legen Sie die Karte 3–5 mm von den Rändern entfernt auf das Glas und schließen Sie den Deckel. Dunkle Ränder in der Vorschau deuten auf einen offenen Deckel hin.
- **Karte berührt den Glasrand:** Schieben Sie die Karte etwas nach innen und scannen Sie erneut, sonst kann der Rand abgeschnitten werden.
- **Falsche Kartengröße beim Drucken:** Stellen Sie im Druckdialog sicher, dass der Maßstab 100 % beträgt und „An Papierformat anpassen“ deaktiviert ist.
- **Scan dauert lange:** Scans mit hoher Auflösung und Fotoscans können Minuten dauern. Gibt es keinen Fortschritt, beendet die App den Scan nach einer Weile. Sie können ihn auch mit ⌘. abbrechen.
- **Keine Mitteilungen:** Erlauben Sie Mitteilungen unter Systemeinstellungen › Mitteilungen › Beam Scan.
