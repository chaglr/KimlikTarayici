# Beam Scan – Help

Beam Scan scant identiteitskaarten, paspoorten, oude foto’s en documenten met meerdere pagina’s via een AirScan-scanner (eSCL) op het netwerk. De app vindt kaarten automatisch, zet ze recht en bewaart of print ze op ware grootte als A4-pdf. Alles gebeurt op je Mac; er worden geen gegevens naar buiten verstuurd.

## Aan de slag

- Je Mac en scanner moeten op hetzelfde netwerk zijn aangesloten. De meeste netwerkmodellen van Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh en Lexmark ondersteunen AirScan.
- Bij de eerste start vraagt macOS toegang tot het **Lokale netwerk**. Kies **Sta toe**. Je kunt de toegang later inschakelen via Systeeminstellingen › Privacy en beveiliging › Lokaal netwerk.
- De scanner wordt automatisch gevonden. De naam en status verschijnen linksboven. Wordt hij niet gevonden, gebruik dan **Via IP-adres…** onder Instellingen › Scanner › Apparaat. Zonder poortnummer worden de gebruikelijke poorten (80, 443, 8080) geprobeerd. Zet voor een versleutelde verbinding `https://` voor het adres.

### Op de iPhone

- Sta toegang tot het **Lokale netwerk** toe wanneer daarom wordt gevraagd. Je kunt dit later inschakelen via Instellingen › Privacy en beveiliging › Lokaal netwerk.
- **Instellingen** en **Beam Scan Help** staan in het menu **Meer** rechtsboven, samen met **Delen…**. De taal van de app kies je in de Instellingen-app, op de pagina van Beam Scan.
- Wissel van type met de tabs bovenaan of door over het midden van het scherm te vegen. De toetscombinaties in deze help zijn voor de Mac.
- Herkenning en het maken van pdf's gebeuren op de iPhone. Verlaat je de app tijdens het scannen, dan wordt de scan geannuleerd; scan opnieuw als je terug bent.

### Demoscanner

Geen scanner bij de hand? Kies **Demoscanner** als apparaat in het scannerpaneel. Die levert voorbeeldkaarten die in de app zijn ingebouwd, zodat je elke stap zonder hardware kunt proberen. Is er na ongeveer tien seconden geen scanner gevonden, dan verschijnt **Probeer de demoscanner** in het scannerpaneel en op het lege scherm.

## Scanmodi

Kies een modus in de bovenste balk of het menu **Scannen**.

### Enkel (⌘1)

Scant kaarten één voor één met stapsgewijze begeleiding.

1. Leg de kaart op de glasplaat, 3–5 mm van de randen.
2. Klik op **Volgende scannen** (⌘T). Een snelle voorvertoning vindt eerst de kaart, waarna alleen het kaartgebied op de gekozen resolutie wordt gescand.
3. Heeft de kaart een achterkant, draai hem dan om en druk opnieuw op ⌘T.
4. Voeg de volgende kaart toe met **Nieuwe kaart** (⌘N).

Als er meerdere kaarten op de glasplaat worden gevonden, stelt de app de modus **Meerdere** voor.

### Meerdere (⌘2)

Scant meerdere kaarten in één keer.

1. Leg de kaarten op de glasplaat met minstens 1 cm tussenruimte en klik op **Scan voorkanten**.
2. Draai kaarten met een achterkant op dezelfde plek om en klik op **Scan achterkanten**. Achterkanten worden aan voorkanten gekoppeld op basis van hun positie op de glasplaat.
3. Kies hoe je wilt bewaren: **Eén pdf** (alle kaarten op A4-pagina’s) of **Aparte pagina's** (een bestand per kaart). Je kunt dit later wijzigen met **Hoe bewaren?**.

### Foto’s (⌘3)

Om oude foto’s op de hoogste resolutie te archiveren (1200 dpi op deze scanner).

1. Leg een of meer foto’s op de glasplaat met ruimte ertussen.
2. Klik op **Scan foto’s**. Elke foto wordt in de voorvertoning gevonden en daarna afzonderlijk in kleur gescand in de fotomodus.
3. Foto’s worden automatisch rechtgezet en bijgesneden. Je kunt ze zo nodig 90° draaien of uit de lijst verwijderen.
4. Kies een map met **Bewaar foto’s…**. Elke foto wordt op volledige resolutie bewaard als JPEG (95% kwaliteit) of TIFF, met de naam `Photo_datum_n`. Bestaande bestanden in de map worden niet overschreven.

Als er geen foto wordt gevonden, wordt de hele glasplaat op 600 dpi gescand. Scannen op hoge resolutie kan enkele minuten duren.

### Documenten (⌘4)

Scant A4-documenten met meerdere pagina’s via scanners met een automatische documentinvoer (ADF).

1. Leg het papier met de te scannen kant naar boven in de invoer en klik op **Documenten scannen**.
2. Je kunt pagina’s herschikken, draaien of verwijderen. Met **Pagina’s toevoegen** start je een nieuwe invoerronde; met **Pagina op glas scannen** voeg je één pagina vanaf de glasplaat toe.
3. **PDF opslaan** voegt alle pagina’s op ware grootte samen in één pdf.

De app meldt een lege invoer, vastgelopen papier of een open invoerklep. Voer identiteitskaarten niet door de documentinvoer; scan ze op de glasplaat.

## Kaarten en bijsnijden

- Kaarten worden automatisch rechtgezet, ook als ze iets schuin op de glasplaat liggen. Staan ze ondersteboven, dan worden ze op basis van de tekst gedraaid.
- De lijst links toont de naam, het documenttype en de gescande kanten van elke kaart. Klik met de rechtermuisknop op een kaart om het type te wijzigen of de kaart te verwijderen.
- Gebruik ⌘+ / ⌘− om te zoomen en ⌘0 om de afbeelding passend of op ware grootte weer te geven.
- Houd voor handmatig bijsnijden ⌥ ingedrukt en sleep over de kaart. Je kunt het gebied ook aanpassen met het toetsenbord en VoiceOver. Return past de uitsnede toe; Escape annuleert. Het handmatig bijgesneden gebied geldt als de kaart zelf en bepaalt de afdrukgrootte.
- Met **Roteer** kun je elke kant afzonderlijk 90° draaien.
- Knijp of scroll met ⌘ ingedrukt om te zoomen; dubbelklik om te vergroten.

## Documentherkenning (Apple Intelligence)

De app herkent elke kaart op je Mac; er wordt niets naar buiten verstuurd.

- De machineleesbare zones (MRZ) op paspoorten, identiteitskaarten en verblijfsvergunningen worden gelezen. TD1-, TD2- en TD3-formaten en lange documentnummers worden ondersteund. Controlecijfers worden geverifieerd.
- Als er geen MRZ is (bijvoorbeeld op een rijbewijs), schat het taalmodel op het apparaat het documenttype en het land in als Apple Intelligence is ingeschakeld.
- Naast elke kaart verschijnt het documenttype. Bij het bewaren wordt een bestandsnaam zoals **2026-10-09_Identiteitskaart** voorgesteld. Je kunt de naam wijzigen in het bewaarvenster.
- Bij het scannen van meerdere kaarten verschijnt een waarschuwing als een achterkant als een ander documenttype wordt herkend dan de voorkant.
- Herkende tekst wordt niet opgeslagen. Alleen het documenttype en het land blijven in het geheugen zolang de app open is.

## Apple Intelligence

Onder Instellingen › **Intelligentie** toont de beschikbaarheidsregel of Apple Intelligence gereed is, uitstaat in Systeeminstellingen, niet beschikbaar is op deze Mac of het model nog wordt gedownload. Als het uitstaat, opent **Open Systeeminstellingen** de systeeminstellingen.

- **Documenten herkennen:** Herkent documenttypen en controleert gekoppelde zijden met OCR en regels op het apparaat. Uitschakelen stopt ook het modelgebruik, naamvoorstellen, automatische sjablonen en waarschuwingen voor verlopen documenten.
- **Apple Intelligence gebruiken:** Controleert eerst MRZ- en documenttitelregels en gebruikt het model op het apparaat alleen als die regels het type niet herkennen, met een limiet van 4 seconden. Deze schakelaar is uitgeschakeld als documentherkenning uitstaat.
- **Bestandsnamen voorstellen:** Stelt bestandsnamen voor op basis van het herkende type met regels op het apparaat.
- **Sjablonen automatisch selecteren:** Stelt met regels op het apparaat een passend sjabloon in totdat je er zelf een kiest.
- **Waarschuwen bij verlopen documenten:** Controleert de vervaldatum in de MRZ met regels op het apparaat en waarschuwt als het document is verlopen.

Alle vijf schakelaars staan standaard aan. Alles blijft op deze Mac; herkende tekst wordt nooit opgeslagen.

## Pagina- en bewaarinstellingen

Het paneel rechts (⌥⌘I) toont de A4-voorvertoning en de uitvoerinstellingen.

- **Indeling:** Automatisch (op grootte), Onder elkaar (twee kolommen) of Naast elkaar (achterkant rechts). In de gestapelde indeling passen vier kaarten met voor- en achterkant op één A4-pagina.
- **Grootte:** Ware grootte (gescand) of ID-kaart (85,6 mm). Met de tweede optie wordt de kaart altijd op de officiële grootte geprint.
- **Extra kaarten:** Ga verder op volgende pagina of Verklein (één pagina).
- **Bestand:** Limiet voor de pdf-grootte: 1, 2 of 5 MB, of Onbeperkt (hoogste kwaliteit). Handig voor e-mail of webformulieren.
- **Bewaar als pdf…** (⌘S) en **Druk af…** (⌘P) gebruiken altijd een schaal van 100%. De geprinte kaart hoort 85,6 mm lang te zijn.

## Instellingen (⌘,)

- **Algemeen:** Taal van de app (Turks, Engels, Duits, Frans, Spaans, Italiaans, Nederlands, Pools). Een taalwijziging gaat in na herstarten.
- **Scanner:**
  - Apparaatkeuze en IP-adres.
  - Resolutie en kleur.
  - **Scanmodus:** Automatisch, Foto of Tekst en afbeeldingen. De fotomodus houdt de pasfoto en kleuren zo dicht mogelijk bij het origineel.
  - **Helderheid** en **Contrast**, als de scanner deze ondersteunt, en een knop om ze terug te zetten.
- **Uitvoer:** De hierboven beschreven pagina- en bestandsinstellingen.
- **Sjablonen:** Ingebouwde documenttypen voor het gekozen **Documentland** (bijvoorbeeld Identiteitskaart, Paspoort, Rijbewijs, Verblijfsdocument, Zorgpas) en je eigen sjablonen. Het sjabloon bepaalt of een document een achterkant heeft. Voordat je eigen sjablonen verwijdert, wordt om bevestiging gevraagd.

## Scannerstatus

De bovenste balk toont de scannerstatus: Gereed, Bezet, Onbereikbaar of Probleem. Klik op de status voor meer informatie.

- Inkt- of tonerniveaus.
- Slaapstand. Een slapende scanner wordt wakker wanneer je begint te scannen.
- Situaties die aandacht vragen: weinig inkt, ontbrekende cartridge, papier op of vastgelopen, open invoerklep en dergelijke.
- Energie-instellingen bij HP-printers. De app toont het als de printer zichzelf na een tijd zonder activiteit uitschakelt. Zet Auto-Off op **Never** op de instellingenpagina van de printer om de scanner bereikbaar te houden.
- De knop **Open webpagina** opent de instellingenpagina van de scanner.

Als de opgeslagen scanner slaapt of uitstaat, blijft hij in de lijst staan als **Opgeslagen scanner (offline)**. De app maakt automatisch weer verbinding zodra hij aangaat. Als de scanner weer gereed is na minstens 30 seconden onbereikbaarheid, meldt de app dit in de statusregel en, als de app op de achtergrond draait, met een macOS-melding.

## Toetscombinaties

| Toetscombinatie | Actie |
|---|---|
| ⌘T | Volgende scan starten |
| ⌘. | Scan annuleren |
| ⌘N | Nieuwe kaart |
| ⌘S | Bewaren als pdf |
| ⌘P | Printen |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Enkel / Meerdere / Foto’s / Documenten |
| ⌥⌘I | Voorvertoningspaneel tonen/verbergen |
| ⌘+ / ⌘− / ⌘0 | Inzoomen / Uitzoomen / Passend maken |
| ⌘, | Instellingen |

## Privacy en beveiliging

- Scannen, herkennen en pdf’s maken gebeurt volledig op je Mac. De app stuurt geen gegevens naar internet.
- Tijdelijke bestanden staan in een map die alleen voor de app is bedoeld en worden automatisch opgeruimd.
- Vóór gebruik wordt het adres van de opgeslagen scanner gecontroleerd aan de hand van de apparaatidentiteit (UUID en model). Een ander apparaat op het netwerk kan zijn plaats niet innemen.
- Bij versleutelde scanners (HTTPS) wordt het certificaat bij de eerste verbinding opgeslagen. Verandert het later, dan wordt de verbinding geweigerd.

## Problemen oplossen

- **"Onbereikbaar":** De scanner staat mogelijk uit of slaapt (druk op de aan-uitknop), of de wifi-verbinding is verbroken. Controleer of toegang tot het lokale netwerk is toegestaan.
- **Geen kaart gevonden:** Leg de kaart 3–5 mm van de randen en sluit het deksel. Donkere randen in de voorvertoning wijzen op een open deksel.
- **Kaart raakt de rand van de glasplaat:** Schuif de kaart iets naar binnen en scan opnieuw, anders kan de rand worden afgesneden.
- **Kaart wordt op de verkeerde grootte geprint:** Controleer in het printvenster of de schaal 100% is en ‘Pas aan pagina aan’ uitstaat.
- **Scannen duurt lang:** Fotoscans en scans op hoge resolutie kunnen minuten duren. Als er geen voortgang is, stopt de app de scan na een tijdje; je kunt ook annuleren met ⌘..
- **Geen meldingen:** Sta meldingen toe in Systeeminstellingen › Meldingen › Beam Scan.
