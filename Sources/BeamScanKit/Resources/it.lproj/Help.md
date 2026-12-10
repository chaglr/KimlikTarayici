# Beam Scan – Aiuto

Beam Scan scansiona carte d’identità, passaporti, vecchie foto e documenti di più pagine con uno scanner AirScan (eSCL) in rete. Rileva e raddrizza automaticamente le tessere, poi le salva o le stampa a dimensioni reali in un PDF A4. Tutto avviene sul Mac; nessun dato viene inviato all’esterno.

## Per iniziare

- Il Mac e lo scanner devono essere sulla stessa rete. La maggior parte dei modelli di rete di Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh e Lexmark supporta AirScan.
- Al primo avvio, macOS chiede l’accesso alla **Rete locale**. Scegli **Consenti**. Puoi attivare il permesso in seguito in Impostazioni di Sistema › Privacy e sicurezza › Rete locale.
- Lo scanner viene rilevato automaticamente e il nome e lo stato appaiono in alto a sinistra. Se non viene trovato, usa **Tramite indirizzo IP…** in Impostazioni › Scanner › Dispositivo. Se non specifichi la porta, vengono provate quelle abituali (80, 443, 8080). Per una connessione cifrata, aggiungi `https://` all’inizio dell’indirizzo.

### Su iPhone

- Consenti l’accesso alla **Rete locale** quando richiesto. Puoi attivarlo in seguito in Impostazioni › Privacy e sicurezza › Rete locale.
- **Impostazioni** e **Guida di Beam Scan** si trovano nel menu **Altro** in alto a destra, insieme a **Condividi…**. La lingua dell’app si sceglie nell’app Impostazioni, nella pagina di Beam Scan.
- Cambia tipo con i pannelli in alto o scorrendo al centro dello schermo. Le abbreviazioni da tastiera di questa guida sono per il Mac.
- Il riconoscimento e la creazione dei PDF avvengono sull’iPhone. Se esci dall’app durante una scansione, la scansione viene annullata; ripetila quando torni.

### Scanner dimostrativo

Nessuno scanner a portata di mano? Scegli **Scanner dimostrativo** come dispositivo nel pannello dello scanner. Restituisce schede di esempio incluse nell’app, così puoi provare ogni passaggio senza hardware. Se dopo circa dieci secondi non è stato trovato alcuno scanner, nel pannello dello scanner e nella schermata vuota compare **Prova lo scanner dimostrativo**.

## Modalità di scansione

Scegli la modalità dalla barra superiore o dal menu **Scansione**.

### Singola (⌘1)

Scansiona le tessere una alla volta, con istruzioni passo passo.

1. Posiziona la tessera sul vetro, a 3–5 mm dai bordi.
2. Premi **Scansiona la successiva** (⌘T). Una rapida anteprima individua la tessera, poi viene scansionata solo la sua area alla risoluzione scelta.
3. Se la tessera ha un retro, girala e premi di nuovo ⌘T.
4. Aggiungi la tessera successiva con **Nuova tessera** (⌘N).

Se vengono rilevate più tessere sul vetro, l’app propone la modalità **Multipla**.

### Multipla (⌘2)

Scansiona più tessere in una sola passata.

1. Posiziona le tessere sul vetro lasciando almeno 1 cm tra loro e premi **Scansiona fronti**.
2. Gira le tessere con un retro senza cambiarne la posizione e premi **Scansiona retro**. I retro vengono abbinati ai fronti in base alla posizione sul vetro.
3. Scegli come salvare: **Un unico PDF** (tutte le tessere su pagine A4) oppure **Pagine separate** (un file per tessera). Puoi cambiare la scelta in seguito con **Come salvare?**.

### Foto (⌘3)

Per archiviare vecchie foto alla risoluzione massima (1200 dpi su questo scanner).

1. Posiziona una o più foto sul vetro, lasciando spazio tra loro.
2. Premi **Scansiona foto**. Ogni foto viene individuata nell’anteprima e scansionata separatamente, a colori e in modalità foto.
3. Le foto vengono raddrizzate e ritagliate automaticamente. Se necessario, puoi ruotarle di 90° o rimuoverle dall’elenco.
4. Scegli una cartella con **Salva foto…**. Ogni foto viene salvata a piena risoluzione come JPEG (qualità 95%) o TIFF, con il nome `Photo_data_n`. I file già presenti nella cartella non vengono sovrascritti.

Se non viene trovata alcuna foto, viene scansionato l’intero vetro a 600 dpi. Le scansioni ad alta risoluzione possono richiedere diversi minuti.

### Documenti (⌘4)

Scansiona documenti A4 di più pagine con scanner dotati di alimentatore automatico di documenti (ADF).

1. Carica i fogli nell’alimentatore con il lato da scansionare rivolto verso l’alto e premi **Scansiona documenti**.
2. Puoi riordinare, ruotare o eliminare le pagine. **Aggiungi pagine** avvia un’altra passata dell’alimentatore; **Scansiona pagina sul vetro** aggiunge una singola pagina dal vetro.
3. **Salva PDF** riunisce tutte le pagine a dimensioni reali in un unico PDF.

L’app segnala se l’alimentatore è vuoto, la carta è inceppata o il coperchio è aperto. Non inserire carte d’identità nell’alimentatore: scansionale sul vetro.

## Tessere e ritaglio

- Le tessere vengono raddrizzate automaticamente anche se sono leggermente inclinate sul vetro. Se sono capovolte, vengono orientate in base al testo.
- L’elenco a sinistra mostra il nome, il tipo di documento e i lati scansionati di ogni tessera. Fai clic con il tasto destro su una tessera per cambiarne il tipo o rimuoverla.
- Usa ⌘+ / ⌘− per lo zoom e ⌘0 per adattare l’immagine o visualizzarla a dimensioni reali.
- Per ritagliare manualmente, tieni premuto ⌥ e trascina sulla tessera. Puoi regolare l’area anche con la tastiera e VoiceOver. Return applica il ritaglio, Escape lo annulla. L’area ritagliata manualmente viene considerata la tessera stessa e le dimensioni di stampa vengono calcolate di conseguenza.
- **Ruota** consente di ruotare ogni lato separatamente di 90°.
- Pizzica o scorri tenendo premuto ⌘ per lo zoom; fai doppio clic per ingrandire.

## Riconoscimento dei documenti (Apple Intelligence)

L’app identifica ogni tessera sul Mac; nulla viene inviato all’esterno.

- Legge le zone a lettura ottica (MRZ) di passaporti, carte d’identità e permessi di soggiorno. Supporta i formati TD1, TD2 e TD3 e i numeri di documento lunghi. Le cifre di controllo vengono verificate.
- Se manca la MRZ (ad esempio su una patente), il modello linguistico sul dispositivo stima il tipo di documento e il paese quando Apple Intelligence è attivo.
- Il tipo di documento appare accanto a ogni tessera e, al salvataggio, viene proposto un nome come **2026-10-09_Carta-d-identita**. Puoi modificarlo nella finestra di salvataggio.
- Nella scansione multipla appare un avviso se il retro viene identificato come un tipo di documento diverso dal fronte.
- Il testo riconosciuto non viene conservato. Solo il tipo di documento e il paese restano in memoria finché l’app è aperta.

## Apple Intelligence

In Impostazioni › **Intelligenza**, la riga di disponibilità indica se Apple Intelligence è pronto, disattivato nelle Impostazioni di Sistema, non disponibile su questo Mac o se il modello è ancora in download. Se è disattivato, **Apri Impostazioni di Sistema** apre le impostazioni di sistema.

- **Riconosci documenti:** Identifica i tipi di documento e verifica i lati abbinati con OCR e regole sul dispositivo. Disattivandolo si interrompono anche l’uso del modello, i suggerimenti dei nomi, i modelli automatici e gli avvisi di scadenza.
- **Usa Apple Intelligence:** Verifica prima le regole per MRZ e titoli dei documenti; usa il modello sul dispositivo solo se le regole non identificano il tipo, con un limite di 4 secondi. Questo interruttore è disabilitato quando il riconoscimento è disattivato.
- **Suggerisci nomi di file:** Suggerisce nomi dal tipo riconosciuto usando regole sul dispositivo.
- **Seleziona modelli automaticamente:** Imposta un modello adatto usando regole sul dispositivo finché non ne scegli uno personalmente.
- **Avvisa per documenti scaduti:** Controlla la data di scadenza nella MRZ usando regole sul dispositivo e avvisa se il documento è scaduto.

Tutti e cinque gli interruttori sono attivi per impostazione predefinita. Tutto resta su questo Mac; il testo riconosciuto non viene mai salvato.

## Impostazioni di pagina e salvataggio

Il pannello a destra (⌥⌘I) mostra l’anteprima A4 e le impostazioni di output.

- **Disposizione:** Automatico (in base alle dimensioni), Una sotto l'altra (due colonne) oppure Affiancate (retro a destra). La disposizione impilata permette di inserire quattro tessere con fronte e retro in una pagina A4.
- **Dimensioni:** Dimensioni reali (scansione) oppure Carta d'identità (85,6 mm). La seconda opzione stampa sempre la tessera nelle dimensioni ufficiali.
- **Tessere in eccesso:** Continua nella pagina successiva oppure Riduci (pagina unica).
- **File:** Limite di dimensione del PDF: 1, 2 o 5 MB, oppure Illimitato (massima qualità). Utile per e-mail o moduli web.
- **Salva come PDF…** (⌘S) e **Stampa…** (⌘P) usano sempre una scala del 100%. La tessera stampata deve essere lunga 85,6 mm.

## Impostazioni (⌘,)

- **Generali:** Lingua dell’app (turco, inglese, tedesco, francese, spagnolo, italiano, olandese, polacco). La modifica ha effetto dopo il riavvio.
- **Scanner:**
  - Scelta del dispositivo e indirizzo IP.
  - Risoluzione e colore.
  - **Modalità di scansione:** Automatico, Foto oppure Testo e grafica. La modalità foto mantiene il ritratto e i colori il più possibile fedeli all’originale.
  - **Luminosità** e **Contrasto**, se supportati dallo scanner, e un pulsante per ripristinarli.
- **Output:** Le impostazioni di pagina e file descritte sopra.
- **Modelli:** Tipi di documento predefiniti per il **Paese dei documenti** scelto (ad esempio Carta d’identità, Passaporto, Patente, Permesso di soggiorno, Tessera sanitaria) e modelli personali. Il modello determina se il documento ha un retro. Prima di eliminare i tuoi modelli viene chiesta conferma.

## Stato dello scanner

La barra superiore mostra lo stato dello scanner: Pronto, Occupato, Non raggiungibile oppure Problema. Fai clic sullo stato per vedere i dettagli.

- Livelli di inchiostro o toner.
- Stato di sospensione. Lo scanner si riattiva quando avvii una scansione.
- Situazioni che richiedono attenzione: inchiostro in esaurimento, cartuccia mancante, carta esaurita o inceppata, coperchio dell’alimentatore aperto e simili.
- Impostazioni di alimentazione delle stampanti HP. L’app indica se la stampante si spegne dopo un periodo di inattività. Imposta Auto-Off su **Never** nella pagina delle impostazioni della stampante per mantenere lo scanner raggiungibile.
- Il pulsante **Apri pagina web** apre la pagina delle impostazioni dello scanner.

Se lo scanner salvato è in sospensione o spento, resta nell’elenco come **Scanner salvato (offline)**. L’app si riconnette automaticamente quando viene riacceso. Quando torna pronto dopo almeno 30 secondi di irraggiungibilità, l’app lo segnala nella riga di stato e, se è in background, con una notifica macOS.

## Abbreviazioni da tastiera

| Abbreviazione | Azione |
|---|---|
| ⌘T | Avvia la scansione successiva |
| ⌘. | Annulla la scansione |
| ⌘N | Nuova tessera |
| ⌘S | Salva come PDF |
| ⌘P | Stampa |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Singola / Multipla / Foto / Documenti |
| ⌥⌘I | Mostra/nascondi il pannello di anteprima |
| ⌘+ / ⌘− / ⌘0 | Ingrandisci / Riduci / Adatta |
| ⌘, | Impostazioni |

## Privacy e sicurezza

- Scansione, riconoscimento e creazione dei PDF avvengono interamente sul Mac. L’app non invia dati a internet.
- I file temporanei vengono conservati in una cartella dedicata all’app e rimossi automaticamente.
- Prima dell’uso, l’indirizzo dello scanner salvato viene verificato tramite l’identità del dispositivo (UUID e modello). Un altro dispositivo della rete non può prenderne il posto.
- Per gli scanner con connessione cifrata (HTTPS), il certificato viene salvato alla prima connessione. Se cambia in seguito, la connessione viene rifiutata.

## Risoluzione dei problemi

- **"Non raggiungibile":** Lo scanner potrebbe essere spento o in sospensione (premi il pulsante di accensione), oppure la connessione Wi-Fi potrebbe essersi interrotta. Verifica che l’accesso alla rete locale sia consentito.
- **Tessera non trovata:** Posizionala a 3–5 mm dai bordi e chiudi il coperchio. I bordi scuri nell’anteprima indicano che il coperchio è aperto.
- **La tessera tocca il bordo del vetro:** Spostala leggermente verso l’interno e ripeti la scansione, altrimenti il bordo potrebbe essere tagliato.
- **Dimensioni errate in stampa:** Nella finestra di stampa, verifica che la scala sia al 100% e che “Adatta alla pagina” sia disattivato.
- **La scansione richiede molto tempo:** Le foto e le scansioni ad alta risoluzione possono richiedere minuti. Se la scansione non avanza, l’app la interrompe dopo un po’; puoi anche annullarla con ⌘..
- **Nessuna notifica:** Consenti le notifiche in Impostazioni di Sistema › Notifiche › Beam Scan.
