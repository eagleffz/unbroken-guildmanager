# Changelog

## 2.4.0 (2026-12-19)

- Neu: Raid-Check. Ein kleines Fenster zeigt vor dem Pull, wem in Gruppe oder Raid Fläschchen, Essen, Elixiere, Waffenöl und Klassenbuffs fehlen (die Zahl auf dem Icon; der Tooltip nennt die Spieler, bald ablaufende gelb, und wer den Buff geben kann). Dazu Balken für Leben und Mana von Raid, Tanks und Heilern, eine Zeile mit Toten, Offline, AFK und anderen Zonen, und die Knöpfe „Boss“ (alles melden), „R“ (Readycheck) und „Trash“ (nur Klassenbuffs). Gemeldet wird nur auf Klick. Im Kampf bleibt der letzte Stand stehen. Klick auf ein Icon schaltet die Prüfung ab, Shift-Klick meldet nur diesen Buff, Strg-Klick flüstert die Betroffenen an. Öffnen mit `/ugm check`, über die neue Zeile in der Raid-Leiste oder automatisch beim Readycheck (abschaltbar unter „Meine Chars“). Offiziere stellen die Flask-Regel ein (nur Fläschchen, oder Fläschchen bzw. beide Elixiere). `/ugm check buffs` listet die eigenen Buffs mit Zauber-ID.
- Neu: Raid-Cooldowns. Kompakte Balken je Spieler und Zauber (Wiedergeburt, Anregen, Gelassenheit, Handauflegung, Göttliches Eingreifen, Segen des Schutzes, Reinkarnation, Totem der Manaflut, Seelenstein, Seele der Macht, Schildwall, Letztes Gefecht) im Stil der Boss-Timer-Balken: grün bereit, laufend füllt sich der Balken von Rot nach Orange bis zur Bereitschaft, grau mit „?“ ohne Meldung. Standardmäßig aus: einschalten mit `/ugm cds` oder im Zahnrad-Menü des Raid-Checks. Jeder Guildmanager meldet seine eigenen Cooldowns der Gruppe (auch das Waffenöl für den Raid-Check); im Bosskampf steht „Stand vom Pull“ darüber, nach der Sendesperre kommt der neue Stand. Laufende Timer überstehen /reload. Klick setzt einen Timer von Hand (nur auf dem eigenen Bildschirm), Rechtsklick öffnet das Menü (festsetzen, Größe, Zeilen je Spalte, Zauber aus- und einblenden, Ansage-Makros anlegen). `/ugm cds` blendet die Balken ein oder aus, `/ugm cds add <ID>` ergänzt einen Zauber. Eigene Demo: `/ugm cds demo`, der Knopf „Cooldowns“ im Demo-Fenster oder das Rechtsklick-Menü der Balken.
- Raid-Check: Fläschchen, Essen und Elixiere mit den Zauber-IDs von WoW Forever (aus der wowsims-Datenbank), samt den neuen Forever-Elixieren und -Fläschchen. Das Waffen-Icon zählt auch Wetz- und Gewichtssteine. Forever kennt keine Kampf- und Wächterelixiere: Die Elixiere sind nach Wirkung in eigene Icons aufgeteilt (Beweglichkeit, Stärke, Angriffskraft, Krit, Zaubermacht, Schulmacht, Intelligenz, Manaregeneration, Heilung, Gesundheit, Rüstung) und zählen nur bei den Rollen, für die sie gedacht sind. Flask-Regel „Fläschchen oder Elixiere“: ein passendes Elixier ersetzt das Fläschchen.
- Neu: Talentbäume. Auf der Charakterseite öffnet „Talente“ die drei Talentbäume des Mitglieds nebeneinander, mit Icons, Rang und Verbindungslinien; bei Dual-Spec schalten zwei Knöpfe zwischen den Specs um, der aktive ist markiert. Jeder Guildmanager ab 2.4 schickt seine einzelnen Talente beider Specs mit (wie bisher die Punkte) und dazu einmal den Baum seiner Klasse; beim Betrachten eines Spielers wird der aktive Spec gelesen.
- Neu: Private Ereignisse und Raids. Im Formular „Neues Ereignis“ gibt es den Haken „Privat“: Nur Eingeladene sehen das Ereignis, im Guildmanager wie im Blizzard-Kalender. Eingeladen wird per Name (mit Vervollständigung) oder mit einem ganzen Loot-Roster auf einmal; nach dem Anlegen lädt der Knopf „Nächsten einladen“ im Ereignis pro Klick einen Spieler ein (mehr lässt das Spiel nicht zu). Private Ereignisse stehen mit „Privat“ markiert in der Liste; nichts davon geht in den Gildenchat oder an die Gilde. Auch andere private Termine aus dem eigenen Kalender stehen jetzt in der Liste.
- Im Formular „Neues Ereignis“ stehen jedem Spieler immer alle Raids zur Wahl. Die Auswahl der Offiziere unter „Verwaltung“ (welche Raids angeboten werden) entfällt.
- Raid-Check-Demo: `/ugm check demo`, der Knopf im Demo-Fenster oder das Menü im Raid-Check zeigen alles mit einem erfundenen Raid; nichts wird gesendet.

## 2.3.5 (2026-12-17)

- Wunschliste und Loot-Listen: Über den Boss- und Raid-Überschriften stand manchmal noch das Icon eines Items aus der Zeile davor.
- Loot-Tabellen aktualisiert (Stand 17.12.): Barrow Deeps mit der Beute der drei Bosse hinter der Brosche der Wächter (Sonya, Del'lynar, Ravus & Darlissa; welcher Boss was droppt, ist noch nicht bekannt, deshalb als eine Gruppe) und drei Rezepten beim Trash; Hyjal-Gipfel mit zwei weiteren Trash-Items; Onyxia mit „Tome of Frost Ward V“ und „Grimoire of Shadow Ward IV“.
- Events: Wer ein Event bearbeiten darf (Ersteller, Offiziere), kann unten über „Char hinzufügen“ weitere Gildenmitglieder per Name einladen. Der Name wird beim Tippen vervollständigt, darunter stehen die passenden Mitglieder (online zuerst, schon Eingeladene nicht); ein Klick dort trägt den Namen ein, „Add“ oder Enter lädt ein, danach ist das Feld frei für den nächsten. Die Eingeladenen stehen dann in der Liste und antworten selbst.

## 2.3.4 (2026-12-15)

- Events: Dungeon- und Raid-Events scheiterten mit „Internal calendar error“, weil das Bild aus dem Kalender fehlte. Jetzt wird das passende Bild gesetzt; gibt es keins, geht das Event wie früher als „Sonstiges“ mit dem Typ vor dem Namen. „/ugm events“ zeigt die Bilder, die der Kalender anbietet.
- Events: Beim Anlegen blieb der Knopf auf „Erstellen …“ hängen. Das Formular wartet jetzt höchstens so lange wie der Kalender und gibt den Knopf danach mit einem Hinweis wieder frei, auch wenn die Antwort unterwegs verloren ging oder ein anderer Tab offen war.
- Raid-Leiste (DKP-HUD): Neuer Knopf „x“ oben rechts schließt sie bis zum nächsten Raid; „/dkp hud“ holt sie vorher zurück.
- Lootcouncil-Demo: Das Lootcouncil-Fenster warf einen Fehler („attempt to concatenate field 'link'“), weil die Demo ihre Drop-Liste unter demselben Namen ablegte wie die aufgestellten Items.

## 2.3.3 (2026-12-15)

- Raidplaner: Bei „Loot: Lootcouncil“ steht das Roster direkt neben den Loot-Einstellungen; dort lässt sich auch gleich ein neues Roster aus dem Line-up anlegen (mit dessen Namen). Der DKP-Pool erscheint nur noch, wenn der Raid DKP nutzt. Das Roster lässt sich auch im Menü „Loot-Einstellungen …“ wählen.
- Icons in den Dropdowns: Loot-Art (DKP, Soft Reserve, Loot Council, beim Start fragen), DKP-Pool (Raid-Icon der Gruppe), Roster sowie im Itemtyp-Menü (Slots, Waffen- und Rüstungsarten).
- Update-Hinweis: Eine neuere Version in der Gilde wird nur noch beim Login im Chat gemeldet (die bekannte aus früheren Sitzungen oder eine in der ersten Minute gesehene). Danach steht sie nur noch in der Titelleiste des Fensters.

## 2.3.2 (2026-12-15)

- Wunschliste: Die Plätze zählen pro Raid (Barrow Deeps #1, #2 …, Hyjal-Gipfel #1 …), in der eigenen Liste, in der Gilden-Übersicht, im O-Dashboard, im Lootcouncil-Fenster („Liste #n“, Tooltip, „Fehlt noch“) und beim Übernehmen. Die Reihenfolge innerhalb eines Raids bleibt, wie sie war.

## 2.3.1 (2026-12-15)

- Wunschliste, Gilde: „Nach Item“ ist nach Raid gruppiert (mit Icon, die Plätze bleiben die der ganzen Liste), ebenso die Liste eines Spielers bei „Nach Spieler“.
- O-Dashboard „Wunschlisten“ und Log mit „Alle Raids“: das Raid-Icon steht vor jedem Item.

## 2.3.0 (2026-12-15)

- Lootcouncil, neu: Lootlisten für Onyxias Hort, Barrow Deeps und Hyjal-Gipfel (Item-IDs und Bosse von thatsmybis.com). Bei Barrow Deeps fehlen dort noch die letzten drei Bosse.
- Lootcouncil-Tab, „Roster“: Offiziere legen Roster an (Roster A, B, …) mit Mitgliedern (von Hand; die Spieler der zugeordneten Line-ups gehören automatisch dazu, auch wer später ins Line-up kommt) und einstellbarer Zahl an Wünschen pro Raid. Außerdem stellen sie ein, wer die Prio und fremde Wünsche sieht und ob Wünsche während des Raids gesperrt sind.
- Raidplaner: Jedes Line-up bekommt ein „Loot-Roster“. Ein Raid, der daraus gestartet wird, nutzt dessen Prio und Wünsche. Ohne Line-up gilt das einzige Roster, falls es nur eines gibt. Sonst wählt der Lootmeister das Roster oben im Council-Fenster; offene Items übernehmen es.
- „Meine Wünsche“: Jeder Spieler setzt pro Roster und Raid seine Wunschliste. Items rechts anklicken oder herüberziehen, dann per Drag & Drop oder mit den Pfeilen sortieren.
- „Lootlisten“: Der Council legt pro Item die Reihenfolge der Klassen (auch mit Talentbaum) fest, ebenfalls per Drag & Drop oder Pfeilen. Man sieht, wer sie wann gesetzt hat und wer sich das Item wünscht (mit Rang).
- Bei der Lootvergabe: Das Council-Fenster hat die Spalten „Prio“ und „Wunsch“ und sortiert danach (nach der Antwort). Die Prio-Zeile zeigt die Reihenfolge und wer sie gesetzt hat. Das Antwortfenster zeigt „Deine Klasse ist Prio N · dein Wunsch #M“. Unter „Fehlt noch“ stehen Spieler, die sich das Item wünschen, aber noch nicht geantwortet haben, zuerst und mit ihrem Wunschrang. Das Lootmeister-Fenster zeigt pro Item die Prio und wer aus der Gruppe es sich wünscht.
- Lootlisten: Filter „Itemtyp“ nach Platz (Kopf, Hals, …), Waffe (Dolch, Schwert, …) und Rüstung (Stoff, Leder, …), jeweils nur, was im Raid droppt.
- Lootcouncil-Tab, Council: Hinter den Antwort-Namen stand ein Kästchen statt eines Pfeils; jetzt ein Doppelpunkt.
- Lootlisten, „Log“: Jede Änderung an Wünschen (gewünscht, entfernt, verschoben) und an der Prio wird mit Zeit und Name festgehalten und mit der Gilde geteilt. Dazu stehen dort die Vergaben aus dem DKP-Buch; der bisherige Tab „Historie“ entfällt. Filter „Zeigen“ (Alles, Vergaben, Wünsche, Prios), Raid (auch alle Raids), Itemtyp, Name oder Item. Im Council-Fenster zeigt der Tooltip, seit wann jemand sich das Item wünscht.
- Sperre: Während des Raids eines Rosters sind Wünsche und Prio standardmäßig gesperrt (abschaltbar unter „Roster“). Offiziere können ein Roster zusätzlich von Hand sperren. Das gilt für alle, auch für Spieler, die offline waren: Änderungen nach der Sperre werden nicht übernommen.
- Mit Forever Leveling BiS: In „Meine Wünsche“ zeigt die Lootliste rechts pro Spec-Zeile (Hauptspec und bis zu drei Nebenspecs aus dessen Einstellungen) eine Spalte mit dem Gewinn, grün oder rot. Ohne das Addon bleibt alles wie bisher.
- Items in allen Listen (Wünsche, Lootlisten, Log, Council- und Antwortfenster): Shift-Klick verlinkt im Chat (öffnet ihn, wenn er zu ist), Strg-Klick zeigt das Item in der Anprobe, angedockt links neben dem Fenster (rechts, wenn links kein Platz ist); der Tooltip nennt beides.
- Spec-Icons in der Klassen- und Talentbaum-Auswahl, in der Prio-Liste und bei den Roster-Mitgliedern. Beim Itemtyp sind Stoff, Leder, Kette und Platte immer wählbar.
- Die alte Prioliste ist kein eigener Tab mehr: Ihre Notizen (Freitext pro Item, für jeden Raid) bearbeitet der Council jetzt in „Lootlisten“ beim gewählten Item oder im Council-Fenster mit „Notiz“ in der Prio-Zeile, also auch für Items aus Raids ohne Lootliste. Die bisherigen Notizen bleiben erhalten.
- Wer ein gewünschtes Item bekommt, verliert es von seiner Wunschliste (bei Entzauberung oder wenn der Lootmeister es behält, nicht). Wünscht er es danach erneut, bleibt es stehen.
- Wird ein Roster gelöscht, verschwinden auch seine Prios, Wünsche und Log-Einträge.
- Aufräumen, damit die gespeicherten und synchronisierten Daten klein bleiben (beim Login und stündlich): gelöschte Roster, Prios und Notizen nach 30 Tagen; Wunschlisten, die 180 Tage nicht geändert wurden; leere Wunschlisten und die von Spielern, die nicht mehr in der Gilde sind, nach 30 Tagen; das Log nach 120 Tagen bzw. über 1000 Einträgen. So Altes wird auch von Spielern, die lange offline waren, nicht wieder übernommen.
- Neuer Tab „Wunschliste“: Jeder führt eine allgemeine Wunschliste mit bis zu 50 beliebigen Items (Shift-Klick, Namen tippen oder Rechtsklick in den Lootlisten). Die eigene Liste ist nach Raid gruppiert (mit Icon; die Plätze zählen über die ganze Liste, die Pfeile schieben innerhalb des Raids). Rechts steht oben das gewählte Item (Notiz, Stufe, erhalten, wer es noch will), darunter gleichzeitig die Lootlisten. Rechts lassen sich die Lootlisten des Councils (Raid, Boss, Trash; Typfilter, Suche, mit Forever Leveling die Gewinne pro Spec) durchblättern: Klick setzt ein Item auf die Liste oder nimmt es herunter, Ziehen sortiert es an der Stelle ein; blau markiert, was schon draufsteht (mit Platz), „+n“ zeigt, wie viele andere es wollen, sortierbar per Drag & Drop, mit kurzer Notiz. Sie bleibt, solange man will. Erhaltene Items werden markiert (automatisch aus dem DKP-Buch oder von Hand) und bleiben stehen, bis man sie entfernt. Unter „Gilde“ sieht jeder alle Listen, nach Items (wie viele wollen es) oder nach Spielern.
- Lootcouncil, „Meine Wünsche“: Knopf „Übernehmen“ trägt Items des gewählten Raids in die Wünsche ein, einzeln oder alle bis zum Limit des Rosters: aus der allgemeinen Wunschliste (in ihrer Reihenfolge) oder die, bei denen der Council die eigene Klasse priorisiert hat (bester Platz zuerst). In der Raid-Lootliste rechts stehen sie blau mit „Liste #n“.
- Wunschliste: Jedes Item bekommt auf Wunsch eine eigene Stufe (BiS, Upgrade, Nice to have; Rechtsklick oder rechts unter „Item“). Sie steht in der Gilden-Übersicht, im O-Dashboard (Anzahl BiS), im Tooltip des Council-Fensters und bei „Fehlt noch“.
- Wunschliste, rechts „Lootlisten“: Knopf „Übernehmen“ setzt die Items des Raids auf die Liste, bei denen der Council die eigene Klasse in einem der eigenen Roster priorisiert hat, bester Platz zuerst, einzeln oder alle (Platz 1 als BiS, sonst Upgrade).
- Itemtyp-Filter (Lootcouncil und Wunschliste) als verschachteltes Menü: Slot, Waffe, Rüstung klappen ihre Untertypen seitlich auf (z. B. Waffe > Einhandschwerter, Rüstung > Stoff).
- Raids als Dropdown mit Icon (Onyxias Hort, Barrow Deeps, Hyjal-Gipfel) statt nebeneinanderliegender Knöpfe: in Meine Wünsche, Lootlisten, Log und Wunschliste. Die Icons stehen auch im Raidplaner (Raidgruppen, Ziel-Raid der Line-ups) und bei „Raid · Boss“.
- O-Dashboard: neuer Bereich „Wunschlisten“ mit den meistgewünschten Items; Klick öffnet sie im Tab.
- Lootcouncil und Wunschliste: Das Council-Fenster zeigt in der Spalte „Wunsch“ ohne Roster-Wunsch den Platz auf der allgemeinen Wunschliste (grau in Klammern) und sortiert danach; der Tooltip nennt Platz, seit wann und die Notiz. „Fehlt noch“, das Antwortfenster, das Lootmeister-Fenster und die Lootlisten (Wer wünscht es sich) zeigen sie ebenfalls.
- Lootlisten: Trash-Drops von Barrow Deeps (Barrow Bastion, Rootsilk Cuffs, Ring of Feral Hunger, drei Rezepte) und Hyjal-Gipfel (sieben Items) als eigene Gruppe „Trash“ (Quellen: foreverchanges.pro, Wowhead).
- Demos: Solange eine Demo läuft, erscheint oben eine Leiste mit „Alle Demos beenden“ (DKP-, Lootcouncil- und Softres-Demo). Auch per /ugm demo off.
- Demo-Fenster (O-Dashboard „Demo“, Knopf in der Demo-Leiste oder /ugm demo): alle Demo-Modi (DKP, Lootcouncil, Softres), Ereignisse im Raid (Leiche looten, Bosskill, Wipe-Anfrage), die Fenster (Lootmeister, Council, Antwort, Punktestand, Soft Reserves, HUD, Tabs) und „Alle Demos beenden“.
- Die Lootcouncil-Demo bringt jetzt Lootlisten mit: ein Demo-Roster mit Klassen-Prios, Wünschen der erfundenen Raider und von dir, Log-Einträgen, einer Council-Notiz und allgemeinen Wunschlisten; die Leiche droppt Items aus Barrow Deeps. Deine allgemeine Wunschliste lässt sich in der Demo ausprobieren, ohne dass etwas gespeichert wird.
- Nachrichten der Offiziere kommen jetzt als Popup: nach dem Login, außerhalb von Kampf und Bossbegegnungen, eine nach der anderen. Der Spieler markiert sie als gelesen. Mit „Später“ kommt das Popup beim nächsten Login wieder. Offiziere sehen in der Verwaltung, wer gelesen hat und wer nicht (Maus über die Nachricht).
- Spiel neu starten (neue Dateien).

## 2.2.1 (2026-12-13)

- Ruf, Ansicht „Gilde“: Die Zellen zeigen jetzt Rufstand und Wert, z. B. „Freundlich (1.234 / 6.000)“, in der Farbe des Rufstands. Bei sehr vielen Spalten wird es zu eng, dann steht nur „(1.234 / 6.000)“ da. Der Tooltip nennt wie bisher alles genau.
- Nur /reload nötig (von einer Version vor 1.61.0: Spiel neu starten).

## 2.2.0 (2026-12-12)

- Events: „Löschen“ sehen nur noch der Ersteller des Events und Offiziere, auch wenn der Kalender es anderen Rängen erlauben würde.
- Das gilt im Guildmanager. In Blizzards eigenem Kalender entscheiden weiterhin die Gildenrechte des Rangs.
- Nur /reload nötig (von einer Version vor 1.61.0: Spiel neu starten).

## 2.1.0 (2026-12-12)

- Call to arms: Die Obere Schwarzfelsspitze (UBRS) ist jetzt eine Gruppe für 10 Spieler. „Gesucht“ wird mit 2 Tanks, 2 Heilern und 6 DDs abzüglich dir vorbelegt, bis zu 9 Spieler lassen sich suchen. Beim Einladen wird die Gruppe automatisch zum Raid.
- Call to arms, Schlachtfeld: neu die Darkspear-Inseln aus Forever (15 gegen 15, Stufe 30–39, 40–49, 50–59 und 60).
- Call to arms: Platz für 12 statt 8 Antworten, Zusagen stehen oben, Absagen darunter.
- Wer noch eine ältere Version hat, sieht Aufrufe für die Darkspear-Inseln nicht, und bei UBRS höchstens 4 pro Rolle.
- Nur /reload nötig (von einer Version vor 1.61.0: Spiel neu starten).

## 2.0.1 (2026-12-12)

- „Guildmanager mit der Gildenbank öffnen“ (Optionen, Bank) ist jetzt ab Werk aus. Das gilt auch für alle, die schon installiert haben: Wer es nutzen will, setzt den Haken einmal neu. Die Bankdaten werden weiterhin gelesen und geteilt.
- Nur /reload nötig (von einer Version vor 1.61.0: Spiel neu starten).

## 2.0.0 (2026-12-12)

Unbroken Guildmanager 2.0. Am Addon ändert sich gegenüber 1.62.1 nichts, die neue Nummer fasst zusammen, was seit 1.45 dazugekommen ist:

- Ruf: eigener Reiter mit den Rufständen der Gilde und deiner eigenen Charaktere, mit Zugewinn und Zielen.
- Keys & Weeklys: Schlüssel, Pix-Weekly, Teile des UBRS-Siegels und Barrow Deeps (Eulenstatuette, Brosche der Wächterinnen).
- Raid-Archiv: Aufzeichnung jedes gestarteten Raids mit Kills, Wipes, Loot und Teilnehmern, dazu Line-ups archivieren. Archivierte Raids zählen nirgends mehr als offen.
- Raidplaner: Externe mit Rolle und Klasse samt gemeinsamer Liste, Offiziersnotiz, neue Anordnung mit eigenem Kasten für die Bank, Nachricht im Gildenchat beim Veröffentlichen.
- O-Dashboard: Übersicht für Offiziere.
- Call to arms auch für Schlachtfelder; Events nennen die fehlenden Rollen und speichern den gewählten Dungeon.
- Übernommen aus Guildy: Ukrainisch, Wahl des Fensters auf J, gemerkte Sortierung der Mitgliederliste und viele Fixes.
- Wer von einer Version vor 1.61.0 kommt: Spiel neu starten, /reload reicht nicht.

## 1.62.1 (2026-12-12)

- Behoben: Archivierte Raids standen weiter in der Offiziersübersicht unter den Raidgruppen („es fehlen: …“). Sie sind jetzt dort weg, ebenso auf der Übersicht, im DKP-Tab („du bist eingeplant in“), im Fenster „Raid starten“ und in der Line-up-Auswahl der Reserven.

## 1.62.0 (2026-12-12)

- Neu auf „Keys & Weeklys“: zwei Spalten für Barrow Deeps (Tiefengrabhügel).
- Eulenstatuette: Haken, wenn die Quest „Unbefleckte Eulenstatuette“ abgegeben ist. Vorher zeigt das Symbol hell, dass der Charakter die Statuette schon hat.
- Brosche der Wächterinnen (Zugang zu den letzten Bossen): Haken, wenn die Questreihe „Das Geheimnis der Tiefengrabhügel“ fertig ist. Vorher zeigen Symbole die fünf Splitter und ob der verderbte Edelstein abgegeben ist; der Tooltip nennt, was fehlt.

## 1.61.0 (2026-12-12)

- Neu: Reiter „Ruf“. Ansicht „Gilde“: eine Zeile pro Mitglied, eine Spalte pro Fraktion, der Rufstand in seiner Farbe. Der Tooltip nennt die genauen Werte und was bis Ehrfürchtig fehlt; der Spaltenkopf zählt die Ehrfürchtigen, ein Klick sortiert danach. Filter Stufe 60, Online, Alle und Namenssuche.
- Ansicht „Meine“: alle Fraktionen deiner Charaktere auf diesem Rechner mit Balken, Zugewinn heute und in den letzten 7 Tagen. Ein Klick auf eine Fraktion setzt ein Ziel; dahinter steht, wie viel fehlt und wie viele Tage es im bisherigen Tempo dauert.
- Offiziere wählen über „Fraktionen“, welche Spalten die Gilde sieht (höchstens 12), auch Fraktionen, die es nur in Forever gibt. Voreingestellt: Argentumdämmerung, Hydraxianer, Thoriumbruderschaft, Holzschlundfeste, Zirkel des Cenarius, Stamm der Zandalar, Brut Nozdormus.
- Geteilt werden nur die Fraktionen der Spalten, und nur wenn das Teilen in den Optionen an ist. Alle anderen Fraktionen, Zugewinne und Ziele bleiben auf deinem Rechner. Mitglieder ohne diese Version erscheinen mit „?“.
- Verwaltung: Für den Reiter „Ruf“ lässt sich wie bei den anderen einstellen, wer ihn sieht.

## 1.60.0 (2026-12-11)

Änderungen aus Guildy 1.28.0 bis 1.30.0 und den Fixes danach (von Conoar) übernommen:

- Neu: Ukrainisch als Sprache (Optionen, Allgemein, Sprache; nach dem Wechsel /reload). Unbroken-eigene Texte (DKP, Raidplaner usw.) bleiben dort Englisch.
- Neu: Optionen, Allgemein, „J öffnet Blizzards Gildenfenster“. J und der Gildenknopf zeigen dann Blizzards Fenster, der Guildmanager-Reiter an dessen rechtem Rand holt Guildmanager zurück.
- Neu: Die Mitgliederliste merkt sich die Sortierung über den Login hinaus. Optionen, Mitglieder: leere Notizen können leer bleiben statt orange „keine Notiz“.
- Neu: Das Kopierfenster des Bank-Kontobuchs hat eine Zeile „Von … bis …“, um nur bestimmte Tage zu kopieren.
- Neu: /ugm throttle listet die letzten „Ihr macht das zu schnell“-Meldungen mit dem, was davor angefragt wurde; /ugm holes hilft bei unsichtbaren Klickflächen.
- Hall of Fame: Jedes Mitglied schickt sein bestes Item pro Slot mit, damit alle dasselbe Item-Level sehen (greift, sobald die Mitglieder diese Version haben).
- Fix: Blizzards verstecktes Gildenfenster fängt keine Klicks mehr über der Titelleiste oder dort, wo ein anderes Addon (z. B. EnhanceQoL) es hingeschoben hat.
- Fix: Loot eines Raids wird in Info & Log zu einem Block zusammengefasst, auch wenn Zeugen in verschiedenen Sprachen spielen; der Ort steht in deiner Sprache.
- Fix: Charakterseite: Mitglieder stehen in der Größe ihrer eigenen Rasse (auch Skyborne) und nicht mehr kurz in Unterwäsche da.
- Fix: Neun russische Texte zeigen keine Kästchen mehr; die Zeile „Nichts passiert“ bricht im Kasten um.
- Neue Sprachdatei in der TOC: nach dem Update das Spiel neu starten, /reload reicht nicht.

## 1.59.1 (2026-12-11)

- Raidplaner: Externe, die schon in Line-ups stehen (Entwürfe und veröffentlichte, auch auf der Bank), kommen beim ersten Öffnen des Raidplaners einmalig mit Rolle und Klasse in die Liste der Externen. Wer aus der Liste entfernt wurde, wird nicht wieder aufgenommen.
- Nur /reload nötig.

## 1.59.0 (2026-12-11)

- Raidplaner: Liste der Externen. Wer über „+ Extern hinzufügen“ eingetragen wird, landet mit Rolle und Klasse in einer Offiziersliste und steht danach in der Mitgliederspalte rechts unter den Gildenmitgliedern zur Auswahl (grau mit „extern“, die Suche filtert mit). Klick setzt ihn in den markierten oder ersten freien Platz, Shift-Klick auf die Bank, Rechtsklick: Bank oder aus der Liste entfernen.
- Die Liste teilen sich alle Offiziere über den Offizierskanal, wie die Entwürfe.
- Nur /reload nötig.

## 1.58.3 (2026-12-11)

- Raidplaner: Neuer Knopf „Archivieren“ oben neben „Löschen“ (Offiziere). Er legt das gewählte Line-up ins Archiv; bei einem archivierten Line-up heißt er „Zurückholen“. Rechtsklick in der Liste geht weiterhin.
- Nur /reload nötig.

## 1.58.2 (2026-12-11)

- Raidplaner: Die Gruppen stehen jetzt in zwei Reihen mit bis zu vier Spalten und werden von oben nach unten, dann von links nach rechts gefüllt (1 3 5 7 / 2 4 6 8). Jede Gruppe ist ein Viertel breit, die Bank steht direkt rechts neben der letzten Spalte.
- Nur /reload nötig.

## 1.58.1 (2026-12-11)

- Raidplaner: Die Bank steht jetzt als eigener Kasten rechts neben den Gruppen statt unten in der linken Spalte. Die Liste der Line-ups links hat dadurch die ganze Höhe.
- Nur /reload nötig.

## 1.58.0 (2026-12-11)

- Raidplaner: Offiziersnotiz pro Line-up, über den Raid-Buffs. Nur Offiziere sehen und bearbeiten sie, auch wenn das Line-up veröffentlicht ist (die Notiz geht nur über den Offizierskanal, nie mit der Raidgruppe an die Gilde). Mehrzeilig, bis 500 Zeichen, wird beim Tippen gespeichert; daneben steht, wer sie zuletzt geändert hat.
- Nur /reload nötig.

## 1.57.0 (2026-12-11)

- Raid-Archiv im Raidplaner: Jeder Raid, der im Addon gestartet wird (Raidplaner „Raid starten“ oder DKP-Tab), wird vom Client des Lootmasters aufgezeichnet: Kills und Wipes mit Dauer, Drops ab Blau (Boss oder Trash), wer welches Item bekommen hat und wie (DKP, 0 DKP/SR/LC, entzaubert, beim Lootmaster, ohne Addon gelootet, nicht vergeben), DKP-Buchungen und wer im Raid dazukam oder ging.
- Links in der Liste steht unter den Line-ups jetzt „Archiv“. Ein Klick auf einen Raid zeigt oben Datum, Dauer, Kills/Wipes, Items und Teilnehmer, darunter einen Zeitstrahl (Kills grün, Wipes rot, Loot lila, mit Tooltips), den Verlauf, die Lootliste und wer dabei war. Offiziere können den Raid umbenennen und löschen (die DKP-Einträge bleiben), CSV-Export wie beim DKP-Tab.
- Ein Klick auf „Archiv“ öffnet die History: alle Raids, filterbar nach Raid und Zeitraum (4 Wochen, 3 Monate, alle), daneben „Loot pro Spieler“ (Items und Raids, Tooltip mit den einzelnen Items).
- Der laufende Raid erscheint live im Archiv (beim Lootmaster sofort, bei den anderen nach jedem Boss). Am Ende geht der Raid an die ganze Gilde; ältere Raids holen sich neue Clients über den normalen Abgleich. Es bleiben die letzten 100 Raids.
- Line-ups lassen sich per Rechtsklick ins Archiv legen (Offiziere); sie verschwinden dann aus der Liste oben und stehen unter „Archiv“, Rechtsklick holt sie zurück.
- Neue Dateien in der TOC: nach dem Update das Spiel neu starten, /reload reicht nicht.

## 1.56.2 (2026-12-11)

- Aufgeräumt (am Addon im Spiel ändert sich nichts): NOTICE.md nachgetragen (1.52.1 bis 1.56.2), README mit Events, Keys & Weeklys, Call to arms, Marktplatz, Reserven und Loot Council, `.gitattributes` hält alle Textdateien bei LF, Release-Workflow auf `actions/checkout@v5`, DEPLOY.md erklärt den Release-Text.

## 1.56.1 (2026-12-10)

- GitHub-Releases funktionieren wieder: Seit 1.43.0 war die CHANGELOG.md länger, als GitHub für einen Release-Text erlaubt (125 000 Zeichen), und der Release schlug fehl. Der Release-Text ist jetzt nur der Abschnitt der jeweiligen Version; die CHANGELOG.md mit der ganzen Geschichte bleibt im Addon und im Git. Am Addon selbst hat sich nichts geändert.

## 1.56.0 (2026-12-09)

- Call to arms für Schlachtfelder: Im Tab Call to arms gibt es jetzt „Dungeon | Schlachtfeld“. Schlachtfeld: Warsongschlucht, Arathibecken, Alteractal oder egal welches, dazu der Stufenbereich (10–19 … 50–59, 60; voreingestellt nach dem eigenen Charakter). Gesucht werden Heiler und „beliebig“ (zusammen höchstens 4), kein Tank. Popup, Antworten, Einladen und Gildenchat-Zeile wie beim Dungeon. Ältere Addon-Versionen bekommen den Aufruf nicht.
- Weekly-Hinweis: Beim Einloggen eines Charakters auf Stufe 60, der die Pix-Weekly diese Woche weder im Questlog hat noch abgegeben hat, kommt eine Chatzeile. Höchstens einmal am Tag pro Charakter; abschaltbar unter Meine Chars > Popups & Hinweise.

## 1.55.1 (2026-12-09)

- Keys & Weeklys: Umschalter „Schlüssel | Weeklys“ und die Raid-ID-Ansicht entfernt; die Weekly (Pix Xizzix) bleibt die erste Spalte der Schlüssel-Ansicht.

## 1.55.0 (2026-12-09)

- Keys & Weeklys: Die Pix-Xizzix-Weekly ist jetzt die erste Spalte der Schlüssel-Ansicht, mit der Überschrift „Weekly“ (Haken = erledigt, sonst die drei Gegenstände als Icons, Klick auf den Kopf sortiert). Der Zeilen-Tooltip zeigt sie mit an. In der Weekly-Ansicht stehen nur noch die Raid-IDs.

## 1.54.0 (2026-12-09)

- Events: Der im Formular gewählte Dungeon/Raid wird jetzt mit dem Event gespeichert und an die Gilde geschickt (statt aus dem Titel geraten). Bild, Levelbereich und Gruppengröße (UBRS 10) sind damit zurück. Gilt für Events, die ab dieser Version erstellt oder gespeichert werden; bei älteren Events einmal bearbeiten, Dungeon wählen, speichern.

## 1.53.1 (2026-12-09)

- Events: Der Eventname wählt keinen Dungeon mehr aus (gab bei LBRS/UBRS falsche Treffer). Die Dungeon-Auswahl im Formular füllt weiterhin den Titel aus; Bild, Levelbereich und Gruppengröße eines bestimmten Dungeons erscheinen in der Liste nicht mehr, die Gruppengröße richtet sich nach dem Typ (Dungeon 5, Raid 40).

## 1.53.0 (2026-12-09)

- Weeklys, Spalte „Pix Xizzix“: Wer die Pix-Quest im Questlog hat, aber noch nicht abgegeben, sieht dort die drei benötigten Gegenstände als Icons, hell = schon dabei, dunkel = fehlt noch. Tooltip: welche der vier Quests, jeder Gegenstand mit Boss und Instanz.

## 1.52.2 (2026-12-09)

- Weeklys: die vier Wochenquests von Pix Xizzix (Blackrock, Düsterbruch, Scholomance/Stratholme, Titanenrelikte) sind jetzt eine Spalte „Pix Xizzix“, Haken = diese Woche erledigt. Der Angelwettbewerb (8193) ist keine Spalte mehr.

## 1.52.1 (2026-12-09)

- Weeklys: die fünf wöchentlichen Quests aus der Forever-Questdatenbank (8193, 96075, 96076, 96087, 96088) haben jetzt eigene Spalten (Haken = diese Woche erledigt). Namen kommen aus dem Spiel bzw. QuestieDB.

## 1.52.0 (2026-12-09)

- Tab „Keys“ heißt jetzt „Keys & Weeklys“ und hat oben einen Umschalter „Schlüssel | Weeklys“.
- Weeklys: pro Mitglied und Raid, ob es auf einer Raid-ID steckt (rot „3/10“ = Bosse tot von gesamt) oder frei ist (grün). Tooltip: getötete Bosse und wann die ID zurückgesetzt wird. Oben rechts der nächste wöchentliche Reset. Spalten erscheinen für jeden Raid, auf dem jemand eine ID hatte; Klick auf den Spaltenkopf sortiert. Jedes UnbrokenGM liest die eigenen IDs aus (nach Einloggen, Bosskill, Quest) und schickt sie an die Gilde.
- Vorbereitet für wöchentliche Quests (eigene Spalten mit Haken), die Liste der Quests folgt.

## 1.52.0 (2026-12-08)

- Neuer Tab „O-Dashboard“ (nur für Offiziere, auch `/ugm offi`).
  - Kacheln: Mitglieder/Spieler, Zugänge und Abgänge der letzten 7 Tage, offene Aufgaben, inaktive Spieler, zu prüfende Beförderungen.
  - **Main hat die Gilde verlassen**: Geht ein Main, während Twinks von ihm in der Gilde bleiben, steht er hier mit allen Twinks und ihrem Stand (offen, neuer Main, eigener Spieler, Twink von …, auch weg). Klick auf einen Twink: zum neuen Main machen (die anderen werden seine Twinks), als eigenen Spieler markieren, anflüstern, Charakterseite, aus der Gilde entfernen. Klick auf den Main: alle Twinks entfernen (ein Klick pro Twink) oder als erledigt markieren. Dazu eine Chatmeldung.
  - **Aufgaben**: Twinks ohne Main, Blacklist-Spieler in der Gilde, Neue ohne Main/Twink-Zuordnung, Beförderungen, Inaktive, Rückkehrer, Mitglieder mit negativen DKP, offene Wipe-Anfragen (eigene und zu beantwortende), Offiziere mit veraltetem Guildmanager, ungelesene Meldungen.
  - **Zu- und Abgänge** mit „neu“ seit dem letzten Besuch, wer gekickt hat (aus dem Gildenlog), ob der Gegangene Main oder Twink war und Blacklist-Warnung beim Beitritt (auch im Chat).
  - **Ränge und Notizen**: jede Beförderung/Degradierung (wer es war, laut Gildenlog) und jede geänderte Notiz bzw. Offiziersnotiz, vorher/nachher im Tooltip.
  - **Neue Mitglieder** (mit Main/Twink-Stand), **Rückkehrer** (lange offline, jetzt wieder da: begrüßen, Raidgruppen, als begrüßt markieren), **Beförderung prüfen** (Mains lange auf dem Probezeit-Rang, Befördern per Klick), **Inaktive Spieler** (alle Charaktere lange offline, ganze Familie entfernen per Klick), **Rekrutierungsbedarf** (pro Raidgruppe besetzt/Größe und welche Rollen fehlen).
  - Ein Abgang zählt erst, wenn das Gildenlog ihn nennt oder der Spieler 30 Minuten in vollständigen Rostern fehlt.
  - Die Meldungen werden zwischen den Offizieren geteilt (DKP-Kanal): Wer einen Abgang zuerst sieht, meldet ihn allen, doppelte werden zusammengeführt, „erledigt“ gilt für alle. Offiziersnotizen bleiben auf dem eigenen Computer, gelesen/ungelesen auch.
  - Management-Tab, „O-Dashboard“: Tage für „neu“, „Beförderung prüfen“ und „inaktiv“ sowie der Probezeit-Rang (Standard: der niedrigste), für alle Offiziere gleich. Ältere Versionen verlieren diese Werte, wenn sie die Gildeneinstellungen speichern.

- Lootcouncil-Fenster: neue Spalte „iLvl“ mit dem durchschnittlichen Itemlevel jedes Bewerbers (wie in der Mitgliederliste), auch im Tooltip der Zeile. Spieler ohne bekannte Daten zeigen „-“.

## 1.51.0 (2026-12-07)

- Raidplaner, Externe: Nach der Rolle wird die Klasse gewählt (oder „Unbekannt“). Externe stehen dann in ihrer Klassenfarbe da und zählen bei den Klassen oben und den Raid-Buffs mit. Klasse später ändern: Rechtsklick auf den Platz oder auf der Bank → „Klasse …“. Die Klasse wird mit dem Raid synchronisiert (Offiziere mit älterer Version verlieren sie beim Speichern).

## 1.50.1 (2026-12-07)

- Schlüssel-Tab, UBRS: statt „2/4“ stehen die vier Teile als kleine Icons in der Zelle (Siegel, Gluthauer, Felsspitzoger, Blutaxt), hell = vorhanden, dunkel = fehlt. Die Spalte ist dafür breiter; der Tooltip zeigt dieselben Icons mit Namen und „fehlt“.

## 1.50.0 (2026-12-07)

- Schlüssel-Tab, UBRS-Schlüssel (Siegel des Aufstiegs): Wer ihn noch nicht hat, zeigt jetzt, wie viele der Teile er schon hat (z. B. „2/4“ in Orange): Schmuckloses Siegel des Aufstiegs und die drei Edelsteine aus der unteren Schwarzfelsspitze (Gluthauer, Felsspitzoger, Blutaxt). Der Tooltip zählt auf, was noch fehlt. Mit abgegebener Quest bei Vaelan zählen alle Teile. Die Angaben kommen, sobald das Mitglied 1.50.0 nutzt.

## 1.49.0 (2026-12-07)

- Raidplaner: Beim Veröffentlichen eines Raids geht eine Nachricht in den Gildenchat, z. B. „Raid veröffentlicht: BarrowGruppe 2 (Barrow), Fr 20:00 – 9/10 Plätze besetzt. Wer eingeplant ist, steht im Raidplaner.“

## 1.48.0 (2026-12-07)

- Fullwipe von DKP oder Lootcouncil: Sobald genug Offiziere bestätigt haben, geht eine Nachricht in den Gildenchat, wer den Wipe angefordert und wer ihn bestätigt hat. Sie kommt vom Anfordernden, beim nächsten Tastendruck (WoW Forever lässt Addons nur dann in den Gildenchat schreiben). Im Demo-Modus nicht.

## 1.47.0 (2026-12-07)

- Raidplaner: „+ Externen hinzufügen“ unter dem Suchfeld. Namen eines Spielers außerhalb der Gilde ins Suchfeld tippen, klicken, Rolle wählen: er kommt in den markierten bzw. ersten freien Platz und wird beim Einladen mit eingeladen. Externe stehen grau mit „extern“ da; Rolle, Bank und Entfernen wie bei allen per Rechtsklick.

## 1.46.0 (2026-12-07)

- Ereignisse, „Im Gildenchat ankündigen“: Der Post sagt jetzt, welche Rollen noch fehlen, z. B. „Es fehlen noch: 1 Tank, 2 Heiler, 3 DDs.“ Gezählt werden die Zusagen nach angemeldeter Rolle bzw. Talenten. Der Tooltip des Buttons zeigt den Zusatz vorab. Bei voller Gruppe oder Ereignissen ohne Gruppengröße bleibt der Post wie bisher.

## 1.45.0 (2026-12-07)

- Charakterseite, Box „Werte“: zeigt jetzt die echten Werte des Charakterfensters (Grundwerte, Talente, Ausrüstung, Verzauberungen, Setboni): Leben, Mana, Primärwerte, Rüstung, Angriffskraft, Treffer %, Krit %, Zaubermacht, Heilung, Zaubertreffer/-krit %, Mana/5, Verteidigung, Ausweichen/Parieren/Blocken %, Widerstände – je nach Klasse. Jedes UnbrokenGM liest die eigenen Werte außerhalb des Kampfes aus und schickt sie mit der Ausrüstung an die Gilde. Buffs zählen mit; eine Messung mit weniger Buffs ersetzt eine mit mehr, die Zahl der Buffs steht in der Box.
- Für Mitglieder ohne aktuelles UnbrokenGM bleibt die Summe der Ausrüstung; Treffer, Krit, Verteidigung, Ausweichen, Parieren und Blocken stehen dort jetzt als Wertung statt als falsche Prozentzahl.

## 1.44.1 (2026-12-07)

- Fehler behoben: „function at line 594 has more than 60 upvalues“ beim Laden der Charakterseite (seit 1.44.0). Die Werte-Liste liegt jetzt in Core/Gear.lua.

## 1.44.0 (2026-12-07)

- Charakterseite: neue Box „Werte“ mit den zusammengezählten Werten der getragenen Ausrüstung (Ausdauer, Rüstung, Primärwerte, Angriffskraft, Treffer/Krit, Zaubermacht/-treffer/-krit, Heilung, Mana/5, Verteidigung, Ausweichen/Parieren/Blocken, Widerstände). Nur Ausrüstung: ohne Grundwerte, Talente, Buffs, Verzauberungen und Setboni.

## 1.43.0 (2026-12-07)

- Aus Guildy 1.27.1 von Conoar übernommen (upstream):
  - Behoben: Angeln und Kochen verschwinden nicht mehr bei jedem Einloggen. Ein Charakter ohne Erste Hilfe verlor beide, bis das Berufsfenster geöffnet wurde, weil Forever die Berufe mit einer Lücke liefert, wo Erste Hilfe stünde.
  - Neu: Beitrittsdatum für Mitglieder, deren Beitritt das Gildenprotokoll nie nennt (der Gildenmeister, der die Gilde gegründet hat, und wer die Gildenurkunde unterschrieben hat). Es gilt dann die älteste Zeile des Protokolls, die sie nennt, als „mindestens seit“. Außerdem per Rechtsklick auf ein Mitglied → „Beitrittsdatum festlegen…“ von Hand, z. B. 14.03.2025. Das bleibt nur auf diesem Rechner und zählt vor allem anderen; „Beitrittsdatum wieder automatisch“ nimmt es zurück.
  - Neu: Offiziere können Namen aus der Liste der Entfernten auf der Blacklist löschen, einzeln („Löschen“ neben „Wieder eintragen“) oder alle („Alle löschen“). Sie verschwinden dort für jeden Offizier mit Guildmanager; ein gelöschter Name kann trotzdem wieder eingetragen werden.
  - Behoben: Beim Gildenmeister zeigt der Bank-Tab bei „Gold heute noch“ „kein Limit“ statt einer vielstelligen Zahl.
  - Geändert: In der Übersicht heißt „Berufe bekannt“ jetzt „Mitglieder mit Berufen“, weil es schon immer Mitglieder gezählt hat.

## 1.42.1 (2026-12-07)

- Loot Council, Spalte „Getragen“ bei Waffen: Ein Zweihänder wird mit Haupt- und Nebenhand verglichen (beide fallen weg). Eine Nebenhand-Waffe, ein Schild oder ein Nebenhand-Gegenstand wird mit einem getragenen Zweihänder verglichen, wenn die Nebenhand leer ist. Einhandwaffen zeigen wie bisher beide Hände.

## 1.42.0 (2026-12-07)

- Loot Council: Ratsmitglieder antworten jetzt direkt im Council-Fenster. Über der Tabelle steht „Deine Antwort:“ mit BiS / Upgrade / Kleines Upgrade / Off-Spec / Passen und einer Notiz für das gewählte Item. Das separate Antwortfenster und der Button „Meine Antwort“ entfallen für den Council; alle anderen bekommen weiter das kleine Antwortfenster.

## 1.41.0 (2026-12-07)

- Leisten oben in allen Tabs: Passen die Buttons links und rechts nicht mehr nebeneinander (schmales Fenster, Tab-Spalte links, lange Texte), rutscht die rechte Gruppe in eine zweite Zeile, statt sich zu überlagern. Wird das Fenster breiter, geht sie zurück.
- Council-Fenster: In der Item-Liste links überschreibt der Gewinnername den Item-Link nicht mehr.
- Raid erstellen: Das Raid-Dropdown läuft bei langen Namen nicht mehr ins Datumsfeld.
- Raid-Leiste: Im Loot Council ohne DKP-Punkte gibt es keinen Bonus-Button (DKP) mehr.

## 1.40.1 (2026-12-07)

- Council-Fenster: Die Buttons unten (Alle Items an den Council, Erledigte entfernen, +30 s, Niemand bekommt es) stehen jetzt nebeneinander statt übereinander.

## 1.40.0 (2026-12-07)

- Lootmaster-Fenster: neuer Befehl `/dkp lm` (auch `/dkp lootmaster`) öffnet/schließt es. Wer es während eines Raids schließt, bekommt im Chat den Hinweis, wie es wieder aufgeht (/dkp lm, Raid-Leiste, DKP → Raid-Werkzeuge).
- Loot Council: Wird das Council- oder Antwortfenster geschlossen, solange noch Items offen sind, kommt der Hinweis „mit /lc wieder öffnen“.

## 1.39.0 (2026-12-07)

- Events: Beim Erstellen/Bearbeiten wird der Dungeon bzw. Raid jetzt über ein Dropdown gewählt (Bild, Name, Stufenbereich) statt über die Kachel-Liste. Der Titel wird wie bisher vorbelegt, solange er nicht von Hand geändert wurde.

## 1.38.0 (2026-12-07)

- Events: Dungeons werden auch an ihrer Abkürzung im Titel erkannt (UBRS, LBRS, BRD, Strat, Scholo, DME/DMW/DMN, RFC, WC, VC, SFK, BFD, SM, RFK, RFD, ZF, Mara, Ony …), als eigenes Wort. Ein Event „UBRS - OnyPre“ zählt damit als Obere Schwarzfelsspitze mit 10 Plätzen: 2 Tanks, 2 Heiler, 6 DD.

## 1.37.1 (2026-12-06)

- Tabs als Spalte links: Die Spalte beginnt jetzt unter dem Gildenwappen, der erste Tab rutscht nicht mehr darunter.

## 1.37.0 (2026-12-06)

- Verwaltung: Wer den Reserves-Tab sieht, ist einstellbar (Alle / Nur Offiziere / Aus), wie bei DKP und Loot Council.

## 1.36.0 (2026-12-06)

- Die Anbindung an auxLoot ist wieder entfernt (aus 1.30.0/1.30.1). Der Guildmanager stellt keine Raid-/Loot-Funktionen für auxLoot mehr bereit; auxLoot 0.13.0 macht Master Loot wieder selbst wie vorher.

## 1.35.1 (2026-12-06)

- Mitgliederliste: Die Zusatzspalten sind wieder da: Raidready, Discord, Main, Spec, Verzauberungen und die eigenen Offiziersspalten. Seit 1.30.0 hatte der auxLoot-Anschluss die öffentliche API-Tabelle ersetzt statt sie zu ergänzen, dadurch meldeten sich die Spalten-Plugins nicht mehr an.

## 1.35.0 (2026-12-06)

- Raidplaner: In der Mitgliederliste rechts gibt es neben der Namenssuche ein Häkchen „Raidready“. Es zeigt nur die Charaktere, die die Offiziere als raidready markiert haben, zusammen mit Level 60 / Online / Alle. Die Wahl bleibt gespeichert.

## 1.34.2 (2026-12-06)

- DKP-Tab: Die obere Leiste schiebt sich nicht mehr ineinander. Lootmaster, Raid erstellen, Raidplaner, die Boni (Pünktlich/Raidende) und Decay stecken jetzt im Menü „Raid-Werkzeuge ▾“; „Raid starten“, „Einstellungen“ und „CSV“ bleiben als Buttons.

## 1.34.1 (2026-12-06)

- Raidplaner: „Raid starten“, „Einladen“ und „Raidgruppen setzen“ stehen jetzt in einer eigenen dritten Zeile über den Gruppen, statt sich in der oberen Leiste mit „Neu“, „Kopieren“ und „Löschen“ zu überlagern.

## 1.34.0 (2026-12-06)

- Lootcouncil-Daten löschen nur noch mit Drei-Offiziere-Regel: In der Verwaltung gibt es unter dem DKP-Fullwipe den Button „Lootcouncil-Daten löschen…“. Zwei weitere Offiziere müssen im Popup zustimmen. Gelöscht werden Rat, Antworttexte und Prioliste, die Loot-Historie im Lootcouncil-Tab beginnt neu; die DKP bleiben. Offline-Clients ziehen beim nächsten Sync nach, alte Daten kommen nicht zurück.
- Verwaltung: Wer den Lootcouncil-Tab sieht, ist einstellbar (Alle / Nur Offiziere / Aus), wie beim DKP-Tab.

## 1.33.0 (2026-12-06)

- Verwaltung: Wer den DKP-Tab sieht, ist jetzt einstellbar (Alle / Nur Offiziere / Aus), wie bei Übersicht, Ruhmeshalle, Attunes, Info und Ränge.

## 1.32.2 (2026-12-06)

- Raidplaner, Loot in zwei Schritten: Zuerst die Loot-Art wählen („1. Loot-Art“). Bei Soft Reserve oder Loot Council öffnet sich direkt danach das Menü „2. Einstellungen: …“ mit genau den Optionen dieses Systems.
- Bei DKP und „Beim Start fragen“ gibt es keine Raid-Einstellungen: Der Knopf „Loot-Einstellungen …“ und die Kurzübersicht werden ausgeblendet. Die Übersicht zeigt nur noch die Werte des gewählten Systems.

## 1.32.1 (2026-12-06)

- Raidplaner, „Loot-Einstellungen …“: Das Menü ist jetzt nach System gruppiert, mit den Überschriften „Soft Reserve“ und „Loot Council“ und den jeweiligen Optionen eingerückt darunter. Eigene Werte des Raids stehen in Gold, Werte aus den Gildeneinstellungen grau mit „· Gilde“. Die Bedienhilfe steht oben, „Einstellungen der Gilde verwenden“ erscheint nur, wenn der Raid eigene Werte hat.

## 1.32.0 (2026-12-06)

- Loot-Council-Demo: `/lc demo` oder der Knopf „Demo“ im Loot-Council-Tab (nur Offiziere). Startet die DKP-Demo mit Loot Council als Lootsystem und öffnet eine Leiche mit epischen Items.
- Im Lootmeister-Fenster „Zum Council“ klicken: 14 erfundene Raider antworten innerhalb der Antwortzeit (BiS, Upgrade, Off-Spec, Passen; manche mit Notiz und getragenem Item). Drei erfundene Council-Mitglieder stimmen danach für eine der besten Antworten. Du kannst selbst antworten, abstimmen und vergeben.
- Nichts wird gespeichert oder gesendet: eigene Items, eigenes Buch, eigene Council-Liste. Das Council-Fenster zeigt „DEMO“ im Titel. `/dkp demo loot` öffnet eine weitere Leiche, `/lc demo` oder „Demo beenden“ beendet die Demo.

## 1.31.0 (2026-12-06)

- Lootsystem „Pro Raid“: Die Einstellungen gehören jetzt in den Raid. Im Management steht bei „Pro Raid“ nur noch eine Erklärung, kein Einstellungskasten mehr.
- Raidplaner: Über den Gruppen gibt es eine zweite Zeile mit „Loot“ (Art) und „Loot-Einstellungen …“. Bei Soft Reserve: Reservierungen und Hard Reserves pro Spieler, Item-Vorschläge ab. Bei Loot Council: Antwortzeit und Stimmen. Klick wechselt zum nächsten Wert, Rechtsklick zurück. Nicht gesetzte Werte kommen grau aus den Gildeneinstellungen.
- Daneben eine Kurzübersicht, z. B. „3 SR · 1 HR · ab Episch“.
- Beim Raidstart gelten die Einstellungen des Raids und gehen an die Raidmitglieder. Listen vor dem Raid übernehmen die Reservierungen pro Spieler der Aufstellung.

## 1.30.1 (2026-12-06)

- Bestätigungsfragen im Kampf: Reine Addon-Aktionen (z. B. Aufstellung oder Raid im Raidplaner löschen) funktionieren jetzt auch im Kampf. Bisher blockierte der „Ja“-Knopf still, die Meldung kam nur im Chat.
- Gildenbefehle, die im Kampf wirklich nicht gehen (z. B. Mitglied entfernen, befördern), zeigen „Im Kampf nicht möglich“ jetzt zusätzlich gut sichtbar in der Bildschirmmitte.

## 1.30.1 (2026-12-06)

- Zusammenspiel mit auxLoot: Ein Raid, der aus einer früheren Sitzung noch läuft, zählt nicht mehr, solange du allein unterwegs bist. auxLoot behält dann in Dungeons und Twinkruns seinen Master Loot.
- Neu in der Schnittstelle: UnbrokenGMAPI.HandlesLoot(), wahr, wenn das Lootmeister-Fenster dieses Spielers den Loot übernimmt (eigener Raid in der Gruppe, Offizier). auxLoot tritt nur dann zurück, also nicht mehr, wenn jemand anderes den Raid führt.

## 1.30.0 (2026-12-06)

- Zusammenspiel mit auxLoot (ab 0.12.0): Läuft im Guildmanager ein Raid (der eigene oder der des Lootmeisters in der Gruppe), übernimmt das Lootmeister-Fenster des Guildmanagers den Master Loot, und auxLoot blendet seinen Master-Loot-Bereich aus. Ohne Guildmanager-Raid (Twinkruns, Dungeons) würfelt auxLoot wie bisher.
- Neue Schnittstelle für andere Addons: UnbrokenGMAPI.RaidRunning(), .LootMode(), .Listen(fn).

## 1.29.0 (2026-12-06)

- Tabs als Spalte links: Statt der Reihe unten (die nie ganz ins Fenster passte) stehen die Tabs jetzt untereinander links im Fenster. Der aktive Tab ist gold markiert, Tabs mit Neuigkeiten pulsieren.
- Optionen → Allgemein: „Tabs als Spalte links“ ist standardmäßig an. Ausgeschaltet kommt die Reihe unten zurück.

## 1.28.0 (2026-12-06)

- Lootsystem „DKP + Loot Council“ heißt jetzt „Pro Raid“ und kann zusätzlich Soft Reserve: Jeder Raid wird per DKP, Soft Reserve oder Loot Council verteilt. Alle drei Tabs sind sichtbar; Bosse und Boni geben immer DKP.
- Raidplaner: neues Feld „Loot“ über den Gruppen (DKP / Soft Reserve / Loot Council / Beim Start fragen). „Raid starten“ übernimmt die Wahl ohne Rückfrage; das Start-Fenster nutzt die Wahl des Raids oder fragt nach. Bei Soft Reserve wird die Liste vor dem Raid übernommen.
- Die Raidmitglieder bekommen die Loot-Art des laufenden Raids mitgeteilt (Lootmeister-Fenster, HUD und Reservierungen richten sich danach).
- Management: Bei „Pro Raid“ stehen die Einstellungen für Soft Reserve und Loot Council gemeinsam im Kasten.
- Raidplaner: Das Symbol vor Raids, in denen du eingeplant bist, war kaputt (★ gibt es in der WoW-Schrift nicht). Jetzt steht dort das Raid-Stern-Symbol. Die Zeile über den Gruppen ist kompakter, damit sie auch in schmalen Fenstern passt.

## 1.27.0 (2026-12-06)

- Raidplaner: Raidgruppen-Fenster und Rosterplaner sind zu einem Tab „Raidplaner“ zusammengelegt. Links stehen die Entwürfe (nur Offiziere) und die veröffentlichten Raids, jeweils mit Datum; ★ markiert Raids, in denen du eingeplant bist.
- Über den Gruppen gibt es eine neue Zeile mit Status, Datum, DKP-Pool, „Veröffentlichen“ und CSV-Export. „Veröffentlichen“ macht aus einem Entwurf einen Raid, den die ganze Gilde sieht (gleiche ID, Listen vor dem Raid bleiben verknüpft).
- DKP-Pool pro Aufstellung wählbar: eigener Pool (bei Entwürfen erst ab Veröffentlichung), allgemeiner Pool oder der Pool eines anderen Raids. „Raid starten“ bucht direkt in diesen Pool.
- Mitglieder ohne Offiziersrechte sehen den Raidplaner nur lesend (veröffentlichte Raids, ohne Mitgliederliste und Bearbeiten-Knöpfe).
- Die „Raidgruppen“-Knöpfe (Dashboard, DKP-Tab, Raid-Start-Fenster, /dkp groups) öffnen jetzt den Raidplaner. Die Raidliste (MC, BWL …) hat ein eigenes kleines Fenster, erreichbar über „Raidliste bearbeiten …“ im Ziel-Menü.
- Neues Lootsystem „DKP + Loot Council“: DKP-Tab und Loot-Council-Tab sind beide sichtbar. Beim Raidstart (Raidplaner oder Start-Fenster) wählt der Lootmeister, ob in diesem Raid per DKP oder per Loot Council verteilt wird. Die Raidmitglieder bekommen die Wahl mitgeteilt. Bosse und Boni geben in beiden Fällen DKP.
- Hinweis: Damit Plätze, Ersatzbank und Pool veröffentlichter Raids erhalten bleiben, sollten alle Offiziere auf 1.27.0 aktualisieren.

## 1.26.2 (2026-12-06)

- Management, Lootsystem: übersichtlicher aufgebaut. Die drei Systeme stehen in einer Zeile, ihre Erklärung als Tooltip auf dem jeweiligen Knopf. Die Einstellungen des gewählten Systems sind in einem eigenen Kasten gruppiert („Einstellungen Soft Reserve“ / „Einstellungen Loot Council“), mit Beschriftung links und Wert rechts. Bei DKP bleibt die Erklärung als Text stehen.

## 1.26.1 (2026-12-06)

- Fehler behoben: Beim Starten oder Ändern eines Raids kam eine Lua-Fehlermeldung aus dem Rosterplaner (TabRoster.lua:571).

## 1.26.0 (2026-12-06)

- Loot Council optional ohne DKP (Management: „Mit DKP“ / „Ohne DKP (nur Loot Council)“). Ohne DKP gibt es keine Boss-DKP, keine Boni und keinen DKP-Reiter; Bosskills werden nur gezählt. Raids werden weiter gestartet und geloggt (für die Teilnahme), der Loot steht im Ledger (Historie).
- Raid-Leiste zeigt ohne DKP die offenen Loot-Council-Antworten statt des DKP-Stands; der Knopf öffnet das Council- bzw. Antwortfenster.

## 1.25.0 (2026-12-06)

- Loot Council als drittes Lootsystem (Management: DKP / Soft Reserve / Loot Council), mit Antwortzeit und Stimmen offen/anonym.
- Lootmeister stellt Items einzeln („Zum Council“) oder alle auf einmal zur Wahl. Alle im Raid antworten im Antwortfenster mit BiS / Upgrade / Kleines Upgrade / Off-Spec / Passen plus Notiz; das getragene Item geht mit. Ohne Addon: „!lc <Nr> bis|up|small|os|pass“ an den Lootmeister flüstern.
- Council-Fenster (/lc): pro Item die Kandidaten mit Antwort, getragenem Item, Raidteilnahme und Loot der letzten 4 Wochen, Kader/Bank (bei Raid aus dem Rosterplaner) und Stimmen; Council stimmt ab, der Lootmeister vergibt (Master Loot oder Handel). Vergabe landet als Loot (0 DKP) im Ledger.
- Neuer Reiter „Loot Council“: Historie (mit Suche), Prioliste vor dem Raid (vom Council gepflegt, gildenweit synchronisiert, im Antwort- und Council-Fenster angezeigt) und Council-Verwaltung (zusätzliche Mitglieder, eigene Texte der Antworten).

## 1.24.0 (2026-12-06)

- Kader-Reserves: Offiziere öffnen im Reserve-Fenster Reserves für eine Aufstellung des Rosterplaners („Für Kader öffnen“). Alle Geplanten (auch die Bank) reservieren schon vor dem Raid, ohne Gruppe; gildenweit synchronisiert wie die DKP.
- Vor dem Raid zählen zuerst die von Offizieren vergebenen Hard Reserves, danach gilt die zeitliche Reihenfolge; eigene Einträge, die nicht zählen, werden markiert.
- Offiziere: Hard Reserves vergeben, sperren/öffnen, „Kader aktualisieren“, „Im Raid übernehmen“ (die Live-Reserves starten mit der Liste) und Löschen. Listenwahl oben rechts im Fenster.
- Rosterplaner: „Raid starten“ startet den DKP-Raid für die Aufstellung mit wählbarem DKP-Pool; DKP gehen an alle Gildenmitglieder in der Gruppe. Bei Soft Reserves wird die Kader-Liste dabei automatisch übernommen.

## 1.23.0 (2026-12-06)

- Rosterplaner: Größe (10, 20 oder 40 Spieler) und Ziel (ein Raid aus der Raidliste) pro Aufstellung einstellbar. Das Ziel setzt die passende Größe; eine nach ihrem Raid benannte Aufstellung übernimmt den neuen Namen. Bei kleinerer Größe rutschen überzählige Spieler nach vorn oder auf die Ersatzbank. Im Ziel-Menü gibt es „Raidliste bearbeiten …“.
- Rosterplaner: Buff-Übersicht unter den Gruppen (grün mit Anzahl, rot fehlend), wie im Raidgruppen-Fenster.
- Rosterplaner: Meldung, wenn die Ersatzbank voll ist (15), statt Spieler stillschweigend wegzulassen.
- Reserves: Vom Raidlead vergebene Hard Reserves kann der Spieler nicht mehr selbst löschen, und sie zählen nicht mehr gegen seine eigenen Hard Reserves.
- Reserves: Lehnt der Host (als Spieler) eine eigene Hard Reserve ab, weil jemand das Item schon reserviert hat, kommt jetzt eine Meldung.

## 1.22.0 (2026-12-06)

- Neu: Rosterplaner (Reiter nur für Offiziere, neben der Verwaltung). Raid-Aufstellungen ohne Schlachtzug planen: 8 Gruppen à 5 Plätze plus Ersatzbank, Mitglieder rechts per Klick einsetzen (Suche, Filter Stufe 60 / online / alle), Plätze per Klick tauschen, Rechtsklick für Rolle, Ersatzbank oder herausnehmen. Oben stehen Anzahl, Tanks/Heiler/DD und die Klassen.
- Mehrere Aufstellungen: neu, kopieren, umbenennen, löschen. Sie werden nur über den Offizierskanal an die anderen Offiziere verteilt.
- „Einladen“ lädt alle Eingeplanten ein, die online sind. „Gruppen setzen“ schiebt im Schlachtzug alle in ihre geplante Gruppe.

## 1.21.0 (2026-12-06)

- Reserves: Soft und Hard Reserves sind getrennt einstellbar. In der Verwaltung gibt es neben „Soft: je n“ jetzt „Hard: je n“ (0 = Hard Reserves vergibt nur die Raidleitung, wie bisher). Beim Öffnen einer Reserve-Runde kann die Raidleitung beide Zahlen für diesen Raid ändern.
- Reserves: Spieler können selbst Hard Reserves setzen (Knopf „Hard“ neben „Reservieren“), bis zur eingestellten Anzahl und nur für Items, die noch niemand sonst reserviert hat. Eigene Hard Reserves lassen sich mit X zurücknehmen, solange die Reserves offen sind.
- Reserves: Item-Autovervollständigung beim Tippen (Item-Datenbank des Marktplatzes), für eigene Reserves und für Hard Reserves der Raidleitung. Vorgeschlagen werden nur Items ab der in der Verwaltung eingestellten Qualität (Standard: Episch), nie Verbrauchsmaterial oder Handwerkswaren.

## 1.20.0 (2026-12-06)

- Reiter neu angeordnet: Dashboard, Chat, Mitglieder, Termine, Berufe, Marktplatz, Bank vorne, danach Übersicht, Ruhmeshalle, Schlüssel, Info & Log, Ränge, Zu den Waffen und der Rest.
- Neu: In der Verwaltung („Blacklist & wer welchen Reiter sieht“) stellen Offiziere per Auswahlmenü ein, wer Übersicht, Ruhmeshalle, Schlüssel, Info & Log und Ränge sieht: Alle, Nur Offiziere oder Aus. Gilt für die ganze Gilde.
- Die Übersicht ist ab jetzt standardmäßig nur für Offiziere. Die bisherigen Häkchen für Ränge und Info & Log werden übernommen.

## 1.19.1 (2026-12-06)

- Termine: Der Einladen-Knopf erscheint jetzt schon ab der ersten Anmeldung und heißt „Alle einladen“. Bis 5 Spieler bleibt es eine Gruppe, ab 6 heißt er „Als Schlachtzug einladen“ und die Gruppe wird zum Schlachtzug.

## 1.19.0 (2026-12-06)

- Neu: Automatischer DKP-Decay. In den DKP-Regeln stellen Offiziere „Automatischer Decay am“ (Wochentag oder Aus) und „um“ (Uhrzeit) ein. Zu diesem Zeitpunkt verliert jeder Pool den eingestellten Decay-Prozentsatz.
  - Ausgeführt wird er von einem Offizier, der dann online ist (oder bis zu 3 Tage später als erster online kommt), nach seiner Ortszeit.
  - Pro Termin zählt er nur einmal, auch wenn zwei Offiziere ihn gleichzeitig schreiben. Ein zurückgenommener automatischer Decay wird nicht wiederholt. Vor dem Einstellen liegende Termine werden nicht nachgeholt.
  - Er steht wie jeder Decay im Ledger („Automatischer Decay 10 %“) und lässt sich dort zurücknehmen; im Chat erscheint eine Zeile.
- Neu: Verwaltung → DKP-Daten: Knopf „Decay-Protokoll“ mit allen Decays (Datum, Prozent, Pool, wer, automatisch oder von Hand, zurückgenommen) und darunter eine Zeile mit Plan, nächstem Termin und letztem Decay.
- Wichtig: Den automatischen Decay verstehen erst Versionen ab 1.19.0. Alle mit älteren Versionen sehen ihn nicht in ihren Kontoständen, bis sie aktualisieren.
- Neue Datei im TOC: das Spiel neu starten, `/reload` reicht nicht.

## 1.18.2 (2026-12-06)

- DKP-Regeln: „Lootmaster ab Qualität“ ist jetzt ein Auswahlmenü mit den Qualitätsstufen des Spiels in ihren Farben (Schlecht bis Legendär) statt eines Zahlenfelds.
- Zahlenfelder (DKP-Regeln, Gebote, Mengen) haben kein rotes x mehr; der Platz bleibt für die Ziffern.

## 1.18.1 (2026-12-06)

- „Meine Chars“ → „Main & Twinks“: Die Zeile „Charakter: [Name] Anzeigen / Ich“ ist dort weg, die Liste rückt nach oben. Wessen Charaktere gezeigt werden, wählen Offiziere weiter oben in der Leiste der Seite. Im eigenen Twink-Fenster (Rechtsklick auf ein Mitglied → Main & Twinks) bleibt die Zeile.

## 1.18.0 (2026-12-06)

- Aus Guildy 1.26.0 und 1.27.0 von Conoar übernommen (upstream):
  - Neu: Eigene Notizen zu Gildenmitgliedern, nur auf diesem Rechner gespeichert und nie verschickt. Rechtsklick auf ein Mitglied → „Meine Notiz…“ oder auf der Charakterseite. Die Notiz steht im Tooltip, auf der Charakterseite und in der Spalte „Meine Notiz“ (über das + am Ende der Spaltenköpfe hinzufügen); die Mitgliedersuche findet sie.
  - Neu: Was passiert ist, während du weg warst. Sobald andere Guildmanager-Nutzer geteilt haben, was sie gesehen haben, zeigt ein Fenster nach dem Einloggen Beitritte, Austritte, Beförderungen, neue 60er, epische Beute und das Bankgold seit dem letzten Ausloggen. Optionen → Allgemein → „Nach dem Einloggen“: Fenster, eine Chatzeile oder aus. Im Tab Info & Log markiert eine Linie, wo das Neue seit dem letzten Besuch endet. `/ugm away` öffnet das Fenster jederzeit, `/ugm away test` zeigt die letzten 48 Stunden.
  - Neu: Optionen → Allgemein → „Öffnet mit“: der Tab, mit dem das Fenster nach dem Einloggen öffnet, oder „Wo ich aufgehört habe“.
  - Neu: Gildenmeister (volle Krone) und Offiziere (hohle Krone) haben Blizzards Krone vor dem Namen, in der Mitgliederliste und in der Online-Liste neben dem Chat.
  - Neu: Knopf „Kopieren“ im Bankbuch: die angezeigten Einträge als Tabelle zum Einfügen in Excel, LibreOffice oder Google Sheets.
  - Neu: Der Tooltip eines Bankplatzes sagt, seit wann der Gegenstand dort liegt und wer ihn eingelegt hat, sofern das Banklog es noch weiß; „Wo es liegt“ nennt den ältesten Stapel.
  - Behoben: „Ihr macht das zu schnell“ wird nur noch als Fehler gemeldet, wenn Guildmanager kurz zuvor dasselbe mehrfach angefragt hat. `/ugm sync` nennt die letzte Meldung.
  - Nicht übernommen: „Main festlegen…“ aus 1.27.0. Guildmanager hat dafür schon seine eigenen, mit der Gilde geteilten Main-/Twink-Verknüpfungen.
- Neue Dateien im TOC: das Spiel neu starten, `/reload` reicht nicht.

## 1.17.0 (2026-12-05)

- Neu: Tab „Schlüssel“ mit Raid-Einstimmungen und Dungeon-Schlüsseln aller Mitglieder: Geschmolzener Kern, Onyxia (Drachenfeueramulett), Pechschwingenhort, Naxxramas sowie Siegel des Aufstiegs, Quintessenz, Skelettschlüssel, Schlüssel zur Stadt, Schattenschmiedeschlüssel, Mondsichelschlüssel, Heiliger Hammer, Scharlachroter Schlüssel und Werkstattschlüssel.
  - Jeder Charakter liest seine eigenen (erledigte Quests, Gegenstände in Taschen, Schlüsselbund und Bank) und teilt sie mit der Gilde. Was einmal gelesen wurde, bleibt (ein Schlüssel in der Bank geht nicht verloren).
  - Filter Stufe 60 / Online / Alle und Namenssuche. Die Spaltenköpfe zeigen, wie viele es haben; ein Klick sortiert danach. „?“ heißt: von diesem Mitglied ist noch nichts bekannt.
- Neu: Knopf mit dem Wappenrock oben rechts in der Titelleiste: wechselt zu Blizzards eigenem Gildenfenster. Der Reiter mit dem Unbroken-Wappen am Rand führt zurück.

## 1.16.1 (2026-12-05)

- Call to arms: in Dungeons und Raids kommt standardmäßig kein Popup mehr. Aufrufe, die in der Zeit eintreffen, erscheinen nach dem Verlassen der Instanz, sofern sie noch laufen. Abschaltbar unter „Meine Chars“ → „Popups & Hinweise“ → „Nicht in Dungeons und Raids“.

## 1.16.0 (2026-12-05)

- Neu: „Meine Chars“ hat rechts den Kasten „Popups & Hinweise“, eine Stelle für alle eigenen Benachrichtigungen:
  - Popups: Markt-Gesuche und Aufträge, Markt-Angebote, Call to arms, Banner bei Stufe 60.
  - Chatzeilen und Töne: neue Marktangebote, alle Gesuche und Aufträge, Blacklist-Warnung, Erinnerung an Events, Erinnerung im Gildenchat, eigene Aufrufe im Gildenchat, DKP-Töne.
  - „Alle aus“ und „Standard“ schalten alles auf einmal. Die Tooltips erklären jeden Schalter; es sind dieselben wie im Marktplatz, den Optionen und im Call-to-arms-Fenster.
- Neu: Das Call-to-arms-Popup lässt sich dauerhaft ausschalten (bisher nur für heute); der Aufruf steht dann nur im Tab.

## 1.15.0 (2026-12-05)

- Neu: Berufe und Marktplatz sind über das Rechtsklick-Menü verbunden.
  - Berufe → Rezept rechtsklicken: „Im Marktplatz bestellen“ öffnet „Suche“ mit dem Gegenstand schon eingetragen; nur noch die Menge eingeben und abschicken (wird zum Handwerksauftrag).
  - Berufe → Hersteller eines Rezepts rechtsklicken: dasselbe, die Notiz sagt „Gern von <Name>“.
  - Marktplatz → Eintrag rechtsklicken, dessen Gegenstand jemand in der Gilde herstellen kann: „In Berufen zeigen“ sucht das Rezept im Berufe-Tab und zeigt, wer es kann (bei geöffnetem Gildenfenster).

## 1.14.3 (2026-12-05)

- Behoben: Berufe von Mitgliedern verschwanden. Bei jedem Einlesen der Mitgliederliste wurden die gespeicherten Daten (Berufe, Rezepte, Abklingzeiten, Ausrüstung, Talente) aller gelöscht, die in dieser Lesung fehlten. Lieferte das Spiel die Liste nur halb (kurz nach dem Login, Offline-Mitglieder ausgeblendet, ein Name noch nicht bereit), traf das viele auf einmal; zurück kamen die Daten erst, wenn das Addon des Mitglieds sie neu schickte. Jetzt wird nur nach einer vollständigen Liste aufgeräumt, und wer fehlt, behält seine Daten noch 14 Tage.

## 1.14.2 (2026-12-05)

- Neu: Eingabefelder (Suchen, Filter, Formulare, Chatzeile) haben rechts am Rand ein kleines rotes x, sobald etwas drinsteht. Ein Klick leert das Feld; Suchen und Filter gehen gleich mit. Bei sehr schmalen Feldern (z. B. Zahlen) und reinen Kopierfeldern gibt es kein x.

## 1.14.1 (2026-12-05)

- Befördern und Degradieren (Mitglieder → Verwalten): Der Button heißt jetzt „Befördern zu <Rang>“ bzw. „Degradieren zu <Rang>“. Daneben zeigt ein kleines Fenster alle Ränge der Gilde: der jetzige Rang des Mitglieds gelb, der neue grün (befördern) oder rot (degradieren).
- Die Bestätigungsfrage davor nennt zu jedem Mitglied „Rang > neuer Rang“ (oder „nicht möglich“, wenn dir der Schritt nicht zusteht).

## 1.14.0 (2026-12-05)

- Neu: Im Event-Fenster gibt es ab 6 Anmeldungen den Button „Als Schlachtzug einladen“. Er lädt alle Angemeldeten ein, die online und noch nicht in deiner Gruppe sind; nach den ersten Einladungen wird die Gruppe zum Schlachtzug. Sichtbar, solange du in keiner Gruppe bist oder sie leitest bzw. Assistent bist. Lässt das Spiel Addons nicht einladen, schreibt jeder Klick auf „Nächsten einladen“ „/invite Name“ in die Chatzeile (Enter schickt es ab).
- Neu: Im Offiziersbereich (Verwaltung) lassen sich die Tabs „Ränge“ und „Info & Log“ für die ganze Gilde ausblenden, unter „Blacklist & Tabs“.

## 1.13.1 (2026-12-05)

- Zu den Waffen: In der Liste der Antworten stand statt des Namens nur „?“ (z. B. „+ ? 60 · Tank“). Jetzt steht dort der Charakter, der zusagt, in Klassenfarbe.

## 1.13.0 (2026-12-05)

- **Zu den Waffen im Gildenchat:** Ein Aufruf kommt zusätzlich als Zeile in den Gildenchat (Dungeon, Levelbereich, wer noch fehlt, Notiz), damit ihn auch Mitglieder ohne das Addon sehen. Offiziere schalten das im Tab Verwaltung ein oder aus („Auch im Gildenchat“, Standard: an). Jeder Spieler kann es für seine eigenen Aufrufe mit dem Häkchen „Auch im Gildenchat ankündigen“ im Tab Zu den Waffen abschalten; die Wahl wird gemerkt.
- **Marktplatz-Popups nie im Kampf:** Was während eines Kampfes neu auf den Marktplatz kommt, erscheint erst danach, jetzt alles (bisher nur der neueste Eintrag), mit „+N weitere“. Nur was dann noch läuft und noch eingeschaltet ist.
- **Marktplatz-Popups abschalten** jetzt auch in den Optionen („Popups für neue Einträge auf dem Marktplatz“), für beide Hälften auf einmal. Die Häkchen „Popup“ unter Suche und Biete und „Keine Popups mehr“ im Popup gibt es weiter.

## 1.12.1 (2026-12-05)

- Zu den Waffen: Das Popup eines Aufrufs erscheint nicht mehr mitten im Kampf. Ein Aufruf, der während eines Kampfes kommt, wartet und erscheint kurz nach dem Kampf, solange er noch läuft. Mehrere wartende Aufrufe kommen nacheinander.

## 1.12.0 (2026-12-05)

- **Blacklist abschaltbar:** Offiziere schalten die Blacklist im Tab Verwaltung für die ganze Gilde ein oder aus (neuer Abschnitt „Blacklist“ unter „Zu den Waffen“). Ausgeschaltet verschwinden für alle mit Unbroken Guildmanager der Tab, die Warnung bei gelisteten Spielern, die Tooltip-Zeile und „Zur Blacklist hinzufügen“ im Rechtsklick-Menü. Die Liste selbst bleibt gespeichert und ist beim Einschalten wieder da. Standard: an.

## 1.11.1 (2026-12-05)

- Verwaltung: Bei „Zu den Waffen“ ragten die Auswahlfelder „Wer darf aufrufen“ und „Pause“ über den Rand des Kastens hinaus. Sie stehen jetzt in einer eigenen Zeile unter dem Häkchen.

## 1.11.0 (2026-12-05)

- **Goldbuch** (neuer Tab, nur für Offiziere): wer wann wie viel Gold in die Gildenbank eingezahlt hat.
  - **Links:** die Summe pro Mitglied im Zeitraum (7 / 30 / 90 Tage / alles), mit Anzahl und letzter Einzahlung. „Twinks zum Main“ fasst alle Charaktere eines Spielers zusammen; der Tooltip zeigt die Aufteilung.
  - **Rechts:** jede einzelne Einzahlung mit Datum, Uhrzeit, Mitglied und Betrag. Ein Klick links zeigt nur die Einzahlungen dieses Mitglieds.
  - **Export als CSV** für eine Tabelle.
  - **Lücken** sind markiert: Das Spiel nennt nur die neuesten 25 Goldbewegungen. Waren es zwischen zwei Besuchen an der Bank mehr, können dort Einzahlungen fehlen. Das Buch bleibt vollständig, wenn regelmäßig jemand mit Unbroken Guildmanager die Gildenbank öffnet; die Ablesungen werden mit der Gilde geteilt.

## 1.10.0 (2026-12-05)

- **Marktplatz als eigener Tab** (nach dem Marktplatz aus GuildOS Unbroken), mit zwei Hälften:
  - **Suche:** ein Formular für alles, was man braucht. Ein Item, das ein Rezept herstellt, wird ein **Handwerksauftrag** (Offen → Übernommen → Geliefert; Zurückgeben, Stornieren, „Meine Mats“). Mit „Fürs Skillen“ oder einer Materialgruppe (Stoff, Leder & Bälge, Erz & Barren, Steine, Kräuter, Verzauberungsmaterial) wird es ein **Skill-Aufruf**: Jeder kann etwas schicken und klickt „Geschickt“, so oft er will. Alles andere ist eine Suche nach einem Item oder Dienst („Hab ich“).
  - **Biete:** wie bisher Items (aus der Tasche ziehen, Shift-Klick, eintippen) und Dienste, mit Preis.
  - **Vorschläge beim Tippen:** alle Items des Spiels; was die Gilde herstellen kann, steht vorne, mit der Zahl der Handwerker.
  - **Bekannte Dienste:** Schlossknacken. Schurken bekommen bei einer Suche danach eine Meldung mit Ton.
  - Im Tooltip stehen die Handwerker der Gilde (online zuerst, mit Spezialisierung) und die Materialliste mit deinem Bestand.
  - **Filter:** Alle · Für mich · Items · Dienste · Meine.
  - **Popup** für neue Einträge, für jede Hälfte abschaltbar. Im Kampf wartet es, bis der Kampf vorbei ist.
- Mit geschlossenem Gildenfenster öffnen /markt (auch /gco) und das Dashboard den Marktplatz in einem eigenen Fenster.
- Aufträge und Aufrufe werden wie der Marktplatz über den DKP-Kanal mit der Gilde geteilt (nur Nutzer von Unbroken Guildmanager).

## 1.9.4 (2026-12-05)

- Fehler behoben: Shift-Klick auf einen Namen im Gildenchat hat eine Blizzard-Fehlermeldung ausgelöst ("ADDON_ACTION_BLOCKED ... SendWho"). Das /who darf ein Addon nicht selbst senden. Jetzt kommt der Name in die offene Chatzeile; ist keine offen, öffnet sich eine Chatzeile mit "/who Name", die man mit Enter abschickt.

## 1.9.3 (2026-12-05)

- Aus Guildy übernommen (Fix vom 4.12.): Gildenliste höchstens alle 10 Sekunden, Gildenprotokoll höchstens alle 30 Sekunden abfragen, egal wie viele Teile des Addons fragen. Vorher konnte der Server „Du machst das zu schnell“ melden. Anfragen innerhalb der Pause gehen einmal an ihrem Ende raus.
- Der Sync-Knopf in der Titelleiste fragt die Gildenliste jetzt über dieselbe Bremse ab.

## 1.9.2 (2026-12-04)

- Zu den Waffen füllt die Rolle jetzt nach der Talent-Spec des gewählten Charakters vor (Schutz-Krieger: Tank, Heilig-Priester: Heiler, Schatten: Schaden; Twinks so, wie der Guildmanager sie zuletzt gesehen hat). Wählst du von Hand eine andere Rolle, gilt sie für diesen Charakter, solange er dieselbe Spec hat; nach einem Spec-Wechsel kommt wieder die Rolle der neuen Spec.
- „Gesucht“ ergänzt deine Rolle zu einer Fünfergruppe: als Tank 0 Tank, 1 Heiler, 3 Schaden; als Heiler 1, 0, 3; als Schaden 1, 1, 2. Von Hand eingetragene Zahlen bleiben, bis sich die Rolle ändert.
- Auch im Popup ist die Rolle so vorausgewählt.

## 1.9.1 (2026-12-04)

- „Zu den Waffen“ ist jetzt ein eigener Tab statt eines Fensters: links der Aufruf (Instanz, Charakter, Rolle, wen du suchst, Notiz), rechts die Antworten mit „Einladen“ und darunter die laufenden Aufrufe anderer, auf die du über „Antworten“ noch zusagen kannst (etwa nach weggeklicktem Popup). Der Tab erscheint nur, solange die Offiziere die Funktion eingeschaltet haben; /cta öffnet ihn. Der Knopf in der Titelleiste ist dafür weggefallen.

## 1.9.0 (2026-12-04)

- Neu: Zu den Waffen. Über den Schlachtruf-Knopf in der Titelleiste oder /cta startest du jetzt eine Dungeongruppe: Instanz, den Charakter, mit dem du mitkommst, deine Rolle und wen du suchst. Alle online mit einem Charakter im Levelbereich, Twinks in der Gilde eingeschlossen, bekommen ein Popup, wählen Charakter und Rolle und sagen zu oder ab. Du siehst die Antworten und lädst mit einem Klick ein.
- Im Popup sind Twinks mit „umloggen“ markiert, Charaktere außerhalb des Bereichs ausgegraut; „Heute keine Aufrufe mehr“ stellt es bis morgen stumm.
- Offiziere schalten es im Tab Verwaltung für die Gilde an oder aus und legen fest, wer rufen darf (alle oder nur Offiziere) und welche Pause zwischen zwei Aufrufen eines Spielers liegt. Die Einstellungen reisen mit den DKP-Regeln mit.

## 1.8.3 (2026-12-04)

- Tabs unten stehen jetzt nebeneinander mit 2 Pixel Abstand statt sich zu überlappen; jeder ist breit genug für seinen Namen. Passen sie nicht ins Fenster, rücken sie enger um ihre Namen.

## 1.8.2 (2026-12-04)

- Mitgliederliste, Spalte Main: bei einem Main mit Twinks steht nur noch „Main“, ohne die Anzahl dahinter.

## 1.8.1 (2026-12-04)

- Tabs unten (ohne Skin, mit Blizzard-Optik): überlappen nur noch leicht statt 14 Pixel, und jeder Tab hat etwas Luft um seinen Namen – „Ruhmeshalle“ und „Info & Log“ liegen nicht mehr aufeinander.

## 1.8.0 (2026-12-04)

- DKP-Regeln wieder einstellbar: neues Fenster „DKP-Regeln“ (DKP-Tab → „Einstellungen“ oder Verwaltung → „DKP-Regeln …“) mit DKP pro Boss, Bonus pünktlich / Raidende, Decay in Prozent, Mindestgebot, Gebotsschritt, Sekunden pro Auktion / Würfelrunde, DKP für erwürfelte Items, Loot-Qualität, Gebote über den Stand und der +1-Regel. Offiziere speichern für die ganze Gilde, alle anderen sehen die Werte; „Standardwerte“ füllt die Felder mit den Vorgaben.
- Tabs unten: liegen mit dem EllesmereUI-Skin nicht mehr übereinander, auch wenn das Skin erst nach dem Fenster kommt.
- Zurück-Button oben: nur noch ein Pfeil statt eines Buttons im Button.

## 1.7.4 (2026-12-04)

- Rezepte nach Stat (Essen, Tränke, Elixiere): neue Spalte „Wert“ mit dem Bonus aus der Beschreibung („+20 Stärke“, bei mehreren Stats gekürzt „+20 Stä +20 Wil“); per Klick auf die Überschrift nach Wert sortierbar (höchster zuerst).

## 1.7.3 (2026-12-04)

- Charakterseite: Die Pfeile zum vorigen/nächsten Mitglied neben „Zurück“ sind mit dem EllesmereUI-Skin wieder sichtbar (das Skin blendete sie aus); fehlt die Textur im Client, stehen dort „<“ / „>“.

## 1.7.2 (2026-12-04)

- Officers edit other players' profiles: in the "My chars" tab a "Player:" box (name, Enter or "Show"; "Me" goes back), or "Edit profile ..." in a member's right-click menu. Discord, real name, main spec and main & alts are then set for that player; the hint line says whose profile it is. The account and options buttons stay with your own.

## 1.7.1 (2026-12-04)

- Recipes: food, potions and elixirs are grouped by the stat they give (Strength, Agility, Stamina, Intellect, Spirit, Attack Power, Spell Damage, Healing, Mana per 5 sec., combined like "Stamina + Spirit"; "No stat buff" last), read from the item's use text in the client's language. The groups fold up like the slots, and the menu next to the filter picks one stat ("Stat: ...").

## 1.7.0 (2026-12-04)

- From Guildy 1.24.0 / 1.25.0 by Conoar (upstream):
  - Guild news in the Info & Log tab: epic and legendary loot and mounts, legacy challenges, level 60 and the guild log's entries, by day, a raid evening's loot in one block; filters Loot, Legacy, Level 60, Guild. Guildmanager users record what they see and share it.
  - Hall of Fame: officers set a guild standard (Customize, Preset menu, "Set my view as the standard"); members keep what they changed themselves.
  - The Overview's comings and goings box shows the guild news too.
  - Menus grow to fit their longest entry.
  - Fixed: guild info is read out of combat only (protected in combat on Forever); two movements close together near the top of the bank chart no longer print on top of each other; the server's throttle message goes to the error handler when Guildmanager had just asked for something.

## 1.6.0 (2026-12-04)

- Marketplace, after the one of GuildOS Unbroken: "Offering" and "Looking for", an item (shift-click, drag from the bags or type its name) or a service (just type it), with quantity, price and note.
  - On the dashboard tab: two sections below the others, "Marketplace: offering" and "Marketplace: looking for", the newest entries; a click opens the answers, "+ New" puts up one, "All" opens the window.
  - The window (/ugm market, /markt): new entry at the top, the list with filter (all, offering, looking for, mine) and the buttons "Want it" / "Have it" and "Whisper"; on your own "Sold" / "Got it" and "Take down", right click also "Still there".
  - Shared with the guild like the officers' board; an entry runs a week after its last change.
  - In the chat: new entries (switchable), and always who wants your offer or has what you look for; a request for something in your bags with a sound.

## 1.5.7 (2026-12-04)

- Tab bar: with EllesmereUI's flat tabs they sit side by side again instead of overlapping (Blizzard's tab art keeps its usual overlap).

## 1.5.6 (2026-12-04)

- Main & alts: one main, n alts – the list shows it as two parts, "Main" (exactly one) and "Alts (n)"; the heading says "Name: 1 main, n alts".
- Adding an alt always goes to the player's main (also when an alt's name is typed as the main), and alts the added character had move along: no alt of an alt.

## 1.5.5 (2026-12-04)

- Main & alts as one list: all characters of the player, the main on top marked "Main", every other one its alt.
  - "Make main" on any alt makes it the main; the old main and all others become its alts in one go.
  - X takes an alt out; the name box for a new alt sits right below the list (no gap any more).
  - "Is a main", "Not an alt", "Automatic" and "Make alt of this main" are gone; "Automatic" is in the right-click menu.
  - The character shown is marked with », the "set by" text is no longer cut off.

## 1.5.4 (2026-12-04)

- Reserves window in a logical order: state, my reserves (only as many slots as allowed, the box right below), hard reserves, all reserves. Without reserves open only the hint shows.
- Raid lead as steps at the bottom: 1. name the raid and open; 2. hard reserves, lock before the pull, post; end after the raid. Another officer only sees "End".
- The input box says why it is greyed out (locked, all reserves used).
- Loot master: one tag per item – "HR » name", "SR (n): names" or "not reserved" – plus who reserved but is not here. The button says what happens: "Give", "Roll among SR" or "Free roll".
- Roll window: a reserver roll has one "Roll" button and "You reserved it: roll!"; a free roll in soft reserve mode is titled as such.

## 1.5.3 (2026-12-04)

- Soft and hard reserves gone over:
  - A reserve is used up when its item is handed out: the winner's soft reserve of it, or the hard reserve (a second copy of the item then goes to the reservers or a free roll). Taking the handing out back gives the reserve back.
  - The roll window comes up only for those a reserve roll or a hard reserve is about. It says "Soft reserve roll" / "Hard reserve", names the reservers, has no "Show DKP" and no off spec button (reservers roll main spec), a hard reserve has no roll buttons. "X gets it." instead of "won for 0 DKP".
  - A tie among reservers is rolled again as a soft reserve roll.
  - The same item cannot be reserved twice by one player.
  - Loot master list and raid bar: "» name" and "Last: item » name" without DKP; the announcement "item goes to name."

## 1.5.2 (2026-12-04)

- New tab "Reserves" in the main window: with the guild on soft reserves it takes the DKP tab's place (and the other way round); the same as the reserves window. The tab row closes up when a tab comes or goes.
- Texts by loot system (soft reserves):
  - loot master window: no DKP standings button (Reserves in its place), no price, no "has N" DKP column, "To the winner: name" without DKP, a hard reserve says "Hard reserve: name";
  - raid bar: your reserves instead of your DKP, its button opens the reserves (SR).
- Reserves window: item names instead of "[item:12345]" (the game is asked for them, the list redraws), the head no longer runs into "My reserves".

## 1.5.1 (2026-12-04)

- Hard reserves: the host gives an item to a player beforehand (item by shift-click, name typed or the target, "HR"). Nobody can soft reserve it (existing soft reserves of it are taken back), the window lists all hard reserves, the host takes one away with X. In the loot master window the item shows "HR: name" and "Give" hands it to them without a roll (when they are in the group).
- Soft reserve demo: /ugm sr demo. The DKP demo's invented raiders reserve its loot, one item is hard reserved, you are the host; /dkp demo loot opens a corpse. /ugm sr demo again (or the DKP demo off) ends it.

## 1.5.0 (2026-12-04)

- New loot system **Soft reserve** (idea after the addon LootReserve), switched on in the Management tab ("Loot system": DKP or Soft reserve, and how many reserves each player gets, 1 to 5). The switch counts for the whole guild and asks first.
- Reserves window (/ugm sr, /softres, "Reserves" in the loot master window and on the dashboard):
  - an officer opens the reserves for the group (with the raid's name), locks them before the pull, posts them into the raid chat, ends them;
  - everyone reserves items by shift-clicking them into the box (from the bags, the chat or a loot addon) and sees all reserves of the raid by item;
  - without Guildmanager: whisper the host "!sr [item]", "!sr" lists, "!sr cancel" takes back;
  - opens by itself for everyone with Guildmanager when the reserves open.
- Loot master window with soft reserves: each item shows who reserved it. "Roll" rolls it out among those of the group who reserved it (the announcement names them), an item nobody reserved goes to a free roll. No auction button, rolled items cost no DKP. Boss DKP keep counting.

## 1.4.11 (2026-12-04)

- Back button in the title bar (arrow right of the version): back to the tab shown before, several steps back. Greyed out when there is nothing to go back to.

## 1.4.10 (2026-12-04)

- My chars: the left box is called "My profile" now (it holds Discord, main spec and real name), with "Discord" as its own heading like the others.

## 1.4.9 (2026-12-04)

- Recipes: enchants are sorted by the slot they go on (boots, bracer, gloves, chest, cloak, shield, weapon, two-hand weapon), not under "Other". Read from the recipe's name (English and German).
- Recipes: the slot groups open and close with a click on their heading (+ / -); right-click a heading to open or close all. Closed groups stay closed.
- Recipes: new "All slots" menu next to the category, to show one slot only.

## 1.4.8 (2026-12-04)

- Dashboard as the first tab of the main window (the book in the title bar opens it). It fills the window and grows with it:
  - six tiles: DKP, place in the pool, raid attendance, enchants, the next raid (when, your answer), guild online (and officers online);
  - six sections: missing enchants, next raids and your raid group, next dungeons & events (new), your items, your DKP history (new: raids, bosses, adjustments, items, decay), the officers' messages.
- The small dashboard window stays: after the login (if switched on) and with /ugm dash.

## 1.4.7 (2026-12-04)

- Events: Upper Blackrock Spire is in the dungeon list again (not under raids), marked "10 players (raid)" instead of the level range. Signing up still asks for 2 tanks, 2 healers and 6 damage dealers.
- Management: UBRS is no longer among the raids to show or hide in the event planner.

## 1.4.6 (2026-12-04)

- Officers' message board moved to the Management tab (own box on the right): type a message (up to 300 characters), post it with Enter or "Post", and see the current messages, each with an X to take it down (with a safety question).
- Dashboard: no more "New" button. Everyone still reads the messages there; officers can still take one down with a right-click.
- The two other boxes of the Management tab are a bit narrower to make room.

## 1.4.5 (2026-12-04)

- Safety questions before critical actions, with who and what is affected:
  - DKP history: right-click "Undo" or "Count again" on an entry (names and amount in the question).
  - Loot master: "Call off" a running auction (the bids and rolls are lost).
  - Options: "Reset all adjustments".
  - Dashboard: taking down an officers' message.
  - Events: removing someone from an event.
  - Members: promoting or demoting several members ("Manage" mode), like removing.
  - The question box grows with its text.
- Title bar: the dashboard button no longer lies under "Customize". The tab's own buttons now start left of it.

## 1.4.4 (2026-12-04)

- Dashboard: character names in class colors show correctly again. Two letters of the color code ("ee...") came before the name, for example for enchanters online and in the officers' messages.

## 1.4.3 (2026-12-04)

- Professions: the recipes of a profession are grouped by slot, in the order of the character window (head, neck, shoulders, back, chest, wrists, hands, waist, legs, feet, rings, trinkets, weapons, off hand, ranged, bags). After the slots come the other item types, then recipes without an item. Each group has a heading with its count, and the chosen sort applies within each group. The search over all professions stays one list.
- The guild window is now on the HIGH layer, like the DKP windows. Frames of other addons (unit frames, meters) no longer show through it, at the guild banker and with J.

## 1.4.2 (2026-12-04)

- Management tab: new list "Raids in the event planner". Officers tick which raids show when creating an event (type Raid). It applies to the whole guild and is synced like the officers' own columns. A raid already picked for an event stays in the list.

## 1.4.1 (2026-12-04)

- Events: sign up with your role. On a dungeon or raid event, "Sign up as" Tank, Healer or Damage. The click signs you up in the calendar too when you have not yet.
  - The role columns use the chosen role first, then what the talents say. Synced to the guild (DROL), gone 3 days after the event.
  - The columns show how many the group needs: a dungeon 1 / 1 / 3, Upper Blackrock Spire 2 / 2 / 6 (10-man raid), a raid 4 / 10 / 26. Full is green, short is orange.
- New event: the dungeon and raid picker shows three to a row and eight rows. Upper Blackrock Spire is now in the raid list.

## 1.4.0 (2026-12-04)

- Player dashboard: everything important for the next raid on one page. It opens after the login (switch it off with "Show after login" at the bottom), from the new book button in the title bar of the guild window, and with /ugm dash.
  - The character with main spec, rank and the raid-ready mark.
  - Four tiles: DKP in the current pool, place in the pool, raid attendance over the last 4 weeks (from the logged DKP raids), enchants x/y.
  - Missing enchants by slot, and which enchanters are online.
  - The next raids from the calendar with your answer, and the raid groups you are planned in, with your role.
  - Your items, with price or how you got them (hover for the item).
  - The officers' messages.
- Officers' message board: officers write messages to the whole guild ("New" on the dashboard, up to 300 characters). Right-click a message to take it down. Synced to the guild (DBRD) and kept on a DKP wipe. A new message shows as a line in the chat.
- Member list: new column "Real name", right beside the character name. Every player enters their own on the "My profile" tab, one for all their characters.
- Management tab: a "Save" button under the officers' own column names.
- Fix: the ready check icons (raid ready) in the member list, the character page and the menus now show (the texture path was broken).

## 1.3.7 (2026-12-04)

- DKP of the raid group: the running bids and rolls no longer show in the list. The "Items" column now shows only items received.

## 1.3.6 (2026-12-04)

- Loot master: the "More" menu has no disenchanter entries and no "Nobody" anymore. It keeps reroll, restart as bidding or rolling, and "Call off".
  - The disenchanter button does those jobs: a left click hands the item out, a right click picks the disenchanter.
  - Once time is up with no winner, the big button closes the item.

## 1.3.5 (2026-12-04)

- Loot master: the disenchanter button now shows the enchanting icon, and "Random" shows the dice. Both buttons are a little wider for their icons.

## 1.3.4 (2026-12-04)

- DKP auction (the bidding window): new button "Show DKP" at the top, beside the close button. It opens the DKP of the raid group, the same window as the loot master's "DKP" button.

## 1.3.3 (2026-12-04)

- Loot master: the "Other..." button is gone again. To give an item to someone other than the winner, click them in the list (or right-click, "Give to them instead"), then click the big button twice, as before.

## 1.3.2 (2026-12-04)

- Loot master: the buttons are now in logical rows and no longer overlap.
  - Row 1: the bidding ("+10 s", "Stop"), with "More" on the right.
  - Row 2: to someone other than the winner ("Disenchanter", "To me", "Random", "Other...").
  - Row 3: the price and the big button.
  - The window is a little larger to make room.

## 1.3.1 (2026-12-04)

- DKP of the raid group: a new column "Items" shows how many items each player got in this raid. Hover a row to see the items with their price, and whether they went by disenchant, to the loot master or at random.
- Loot master: new button "Other..." for the manual override. It lists everyone in the group (the guild online when you are alone), in class colors, bidder or not. The one you pick gets the item instead of the winner: click the big button twice. This works while bidding is still open too.

## 1.3.0 (2026-12-04)

- Member list: four columns of the officers' own, text fields of up to 256 characters per member.
  - Officers name them on the Management tab ("Own columns of the member list"). A column without a name shows as "Field 1" to "Field 4".
  - Officers fill them by right-clicking a member, "Edit: <column>". Enter saves.
  - Per column, officers choose "Visible to everyone"; otherwise only officers see it. Hidden is not secret: the data still reaches every Guildmanager in the guild.
  - Synced to the guild (DFLD) and kept on a DKP wipe. The CSV export of the member list includes the columns you can see.
- Loot master:
  - "To me" and "Random" are now buttons in the window, beside the disenchanter button, instead of entries in "More".
  - Right-clicking the disenchanter button lists everyone in the group (the guild online when you are alone), in class colors. The one you pick becomes the disenchanter. A left click hands the item to them as before. The button now works between items too, to set the disenchanter in advance.

## 1.2.5 (2026-12-04)

- Member list: the activity column ("Act.") is gone. The overview and the character page keep the activity score.

## 1.2.4 (2026-12-04)

- Member list: the activity column ("Act.") is hidden from the start. Customize, "+" brings it back. The overview keeps the activity score.

## 1.2.3 (2026-12-04)

- Member list: the "Enchants" column now sits beside "iLvl" by default. Before, it came last and slipped past the right edge with many columns. If you dragged columns into your own order, it stays at the end; drag it where you want it.

## 1.2.2 (2026-12-04)

- Raid groups:
  - Each player shows their spec icon, the main spec they chose on "My chars" first, else the talents'.
  - Raid-ready players get a small check before their name and are listed first among those online.
  - Hovering a player shows their spec ("main spec" when they chose it) and whether they are raid ready.
  - The right-click role menu marks the main spec's role. A left click adds the player in that role.
- Member list: when the columns are wider than the window, they now give way so none slips past the right edge. Notes and zone give way most, and level and name never. Your stored widths are not changed.
- Upstream fixes from Guildy 1.23.1 to 1.23.3 by Conoar:
  - A record counts as sent from its first part, so a member who logged in while it was on its way gets it offered again.
  - A record whose next part the game held back for nearly a minute starts again, at most twice.
  - Events tab: "Delete" shows wherever Blizzard's calendar lets you remove the event. For example, a guild master can now delete spam events.

## 1.2.1 (2026-12-04)

- Enchants: the slots that count now follow WoW Forever's enchants (conquestcapped.com's guide). The neck (Enchanting), the head and legs (arcanums and librams) and off-hand items ("Off-Hand Wisdom") count too, both in the "Enchants" column and in the gear list's "no enchantment" marks. Shoulders (Zandalar signets) are left out until Zul'Gurub is on the server.

## 1.2.0 (2026-12-04)

- CSV export: WoW cannot write files, so the CSV opens in a window, already selected, to copy with Ctrl+C into a spreadsheet. The separator is ";" on German and other European clients and "," on English ones.
  - DKP tab, "CSV" button: the standings of the pool or of all pools, the ledger as shown, the last raid.
  - Ledger: right-click a raid to export it.
  - At a raid's end its export opens for the loot master. It lists who was there, the DKP and the items, with a total per player. You can turn this off in the "CSV" menu.
  - Raid groups window: "CSV" exports the group (role, class, level, spec, DKP).
  - Member list: "CSV" exports the members shown, with the plugin columns.
- Member list: new column "Enchants" showing x/y, the enchanted of the enchantable slots that hold an item (chest, feet, wrists, hands, back, weapons), from the synced gear. Green means all are there.
- Member list: new column "Raid ready". Officers mark a character as raid ready or not yet, by right-clicking a member or with the button on the character page. The character page shows it, with who set it and when. It is synced to the guild.
- "My chars": set the main spec of this character. Druids choose feral as cat (DPS) or bear (tank). The main spec is used instead of what the talents say in the Spec column, the tooltip, the raid groups' roles and the gear's stat weights. It is synced to the guild.
- Loot master, taken over from auxLoot's fixes:
  - After a master loot give, UnbrokenGM checks whether the item left the loot window. If the game refused it (out of range, bags full, not eligible), it says so and puts the item on the trade list.
  - When the game hides the loot candidates' names, it now says to use the game's loot window.
  - New "To a random raider" in "More" hands out an item nobody wanted, for free. In the ledger, it does not count as an item won for "+1".
- DKP demo mode is for officers only.
- Window layers: the DKP windows, the raid groups window, the trade list and the raid bar now come to the front when clicked or opened. The raid bar is on the same layer as the loot master, so it no longer slips under bags, action bars or the guild window.

## 1.1.9 (2026-12-03)

- Fixed: the member tooltip lost its icons (race, class, spec, professions) and its gold rules with EllesmereUI's skin; they now sit on a layer of their own the skin leaves alone.

## 1.1.8 (2026-12-03)

- Member list: every column shows from the start ("Member for", "Spec" and the plugin columns too); hide what you don't want with Customize, x. Columns you hid yourself stay hidden.

## 1.1.7 (2026-12-03)

- Raid groups window: "Save" button beside "Delete" (name and date as typed, sent to the guild).

## 1.1.6 (2026-12-03)

- DKP tab: "Create raid" (officers) sets up a raid in one small window (name, size, raid, date) and saves it as a raid group for the guild, without opening the raid groups window or starting the raid.

## 1.1.5 (2026-12-03)

- The "My chars" tab now stands before "DKP".

## 1.1.4 (2026-12-03)

- Mains & alts: only characters in the guild are linked automatically. Characters outside the guild are only shown (grey, "not in the guild"): this account's others with "Assign", alts set by hand with who set them. Typing a name outside the guild under "Add alt" assigns it by hand; it counts once the character joins.
- Right-click menus: rows of the alts list (show here, character page, make it the main, whisper, remove/assign, copy name), the Hall of Fame ranking and the members of a rank (the member menu), the DKP player menu ("Main & alts ...").
- Sync button in the title bar, left of the cog: sends the own data to the guild at once (guild data and the DKP channel) and asks for the member list anew; at most every 15 seconds.

## 1.1.3 (2026-12-03)

- Member list: columns "Discord" (the player's Discord name) and "Main" (for an alt its main, for a main with alts "Main (n)"; sorting keeps each player's characters together). Shown from the start; drag them where you want them, x hides them.
- Right click on a member: "Main & alts ..." opens the editor (officers for anyone, everyone else for their own characters).

## 1.1.2 (2026-12-03)

- The profile tab is now called "My chars".

## 1.1.1 (2026-12-03)

- "Family" is now called "My characters" (on other players' pages "Characters of <main>"), also on the profile tab.

## 1.1.0 (2026-12-03)

- Overview: the time window and rank filter apply to every chart.
- Rolls: the "+1" rule for main spec rolls (fewer items this raid first, a DKP setting, on by default); items won this raid shown beside the names in the loot master, roll and bid windows.
- DKP full wipe: an officer requests it on the management tab, two more officers approve in a popup ("X wants to start a fullwipe"), then all DKP data (balances, ledger, settings, running raid) is deleted on every client, also on those that were offline; old data can no longer come back through the sync. Raid groups stay. Demo: `/dkp demo wipe`.
- Management tab (officers and higher only, hidden for everyone else): DKP data (stats, sync now, decay, reset, full wipe with request status and the last wipe). The DKP tab's settings button leads there; the old settings dialog is gone, so the DKP rules keep their stored values (or the defaults) for now.
- Main & alts by hand: every player sets the main and the alts of their own characters, officers those of anyone ("Edit" at the family on the character page, `/ugm twinks [name]`). Set by hand counts before guild notes and shared character lists; shared with the guild over the DKP sync and kept on a full wipe. DKP stay with each character.
- Profile tab (every player): the own Discord name (shared with the guild, shown on the character page beside the family; one per player, kept with the main), main & alts of the own characters, characters on this account, options.

## 1.0.0 (2026-12-02) · Unbroken Guildmanager

First version of Unbroken Guildmanager, a fork of Guildy 1.23.0 by Conoar (GPL-3.0-or-later). What was
changed and added is listed in NOTICE.md.

- Renamed: folder `UnbrokenGuildmanager`, command `/ugm`, saved data `UnbrokenGMDB`, own addon message
  prefixes (no clash with Guildy in the same guild).
- New: DKP manager with one pool per raid group, overview of all pools, manual adjustments, decay,
  reset with confirmation, raid start and end in the ledger.
- New: raid start in steps (raid group, disenchanter, start), boss kill popup to give DKP.
- New: loot master (auction or roll, winner picked by default, disenchant button with comment, undo,
  ties, invalid rolls, countdown, trade helper), bid and roll window, raid bar with reminders, sounds.
- New: raid groups (10/20/40, level 60), roles with icons, raid buffs, invite, shared with the guild.
- New: overview roles by talents, rank filter, level 60 apart from 50-59, time windows 3 and 7 days.
- New: spec column in the member list (formerly the plugin Guildy_Spec), right click menus, demo mode.

---

The entries below are Guildy's own history, up to the version the fork started from.
## 1.23.0

- New: an event can be posted to guild chat again and again until it starts, not just once. "Announce
  in guild chat" in the Events tab now shows for the event's creator and for anyone the calendar lets
  edit the event (usually officers), so they can post it even when the creator is offline. After a post
  the button stays greyed out for 5 minutes for that event, and its tooltip says when you can post it
  again. Later posts read "Reminder: …" rather than "New event: …". The post when an event is created
  and the reminder 30 minutes before it starts stay as they were. Suggested on CurseForge, thank you!
- Fixed: gear, talents, professions and other shared records could fail to reach guild members who were
  offline when the record changed. Once a record had been sent to the guild, Guildy treated it as sent
  for the rest of the session, so it was never offered again to anyone who logged in later. A guild
  master's gear, for example, stayed unknown to everyone who wasn't online when it changed. Guildy now
  counts only what went out after a member's login as already sent to them.
- Changed: less addon traffic after someone logs in. When several Guildy users queue the same record for
  the newcomer, each one now checks again right before sending and drops its copy if someone else
  already sent it. A record counts as sent only once all of its parts have gone out.

## 1.22.1

- Fixed: in big guilds with many Guildy users, Guildy cost CPU time in the background whenever someone
  logged in. Each part of their summary made every other Guildy work out everything it knows about the
  whole guild again, seven times over. Guildy now works it out once for all the summaries that arrive
  together, and again only when something changed. Messages from someone sending too many are dropped
  before they are unpacked, not after.

## 1.22.0

- Changed: the item level the guild compares now counts the best item seen in each slot, not only what
  someone wore when their gear was last read. A resistance, PvP or fishing set no longer costs anyone
  their place in the Hall of Fame. Rings and trinkets count the best two, and a two-hander is weighed
  against main hand plus off hand. The Hall of Fame, its title card, the character page, the Members
  tab and the Overview all use it. When it is higher than what someone wears now, the tooltip in the
  Hall of Fame shows both.
- Changed: the item level is hard to fake. Each Guildy works it out on its own and never takes the
  number from someone else. Item levels come from the game, not from what is sent, and an item that
  doesn't fit its slot or needs a higher level than the character has counts nowhere. Only gear the
  game confirmed is kept for good: your own, an inspect by you, or an inspect another Guildy user
  shared. What a member sends about themselves counts only as the gear they wear now. A member whose
  gear Guildy can't check shows no item level, rather than the one their statistics claim.
- Fixed: shared statistics dated more than five minutes ahead are refused. Before, a record with a
  date far in the future would have stayed in the Hall of Fame for good.

## 1.21.0

- New: Guildy in Korean (한국어), translated by CryAngel, thank you! It follows the game's language, or
  pick it under Language in Guildy's options. Talent tree names now also show in Korean on a Korean
  game client.
- Guild notes in Korean now link alts to their main: 부캐 and 본캐 count like Alt and Main, also with
  endings (부캐릭터, 본캐는), and a name may be followed by 의 or 님 ("홍길동의 부캐").
- Changed: Guildy now says "alt" instead of "twink" in every language, since outside German "twink" can
  read as an insult. Guild notes that say "Twink" still link alts to their main as before.
- Fixed: the item level chart in the Overview's endgame view showed nothing above item level 59. A new
  member read without real gear (item level 0) stretched the chart down to 0, and the best equipped fell
  off its right end. Readings below item level 45 now stay out of the chart, and the chart always
  reaches the highest item level in the guild.
- Changed: whenever a filter is on in the Members tab, a gold strip above the list says which, for
  example "Filter: Rogue · Online only" or, after a click on the Overview's item level chart, "Filter:
  Item level 62 · Level 60 · Active in the last 1 month". The Overview's filters have no button of
  their own, so before only the count hinted at them. "Show all" in the strip lists everyone again.
## 1.20.1

- Fixed: clicking beside or below Guildy's window (when it doesn't fill the screen) could open a
  whisper to a guild member. Blizzard's own guild chat lies invisible under Guildy, and it stretched
  far past Guildy's window to the edges of the screen, so those clicks landed on names in it. It now
  stays under Guildy's window. Reported by Jayshua, thank you!

## 1.20.0

- New: "Manage" in the Members tab, for officers who may promote, demote or remove. Pick members (click,
  Shift+click for a range, or "All shown" after filtering), then Promote, Demote or Remove. A small
  dialog steps through them: the game takes one click per member, so its button names the next one
  and waits until the guild roster shows the change before it moves on, which keeps a double click from
  promoting anyone twice. Members you may no longer change are skipped. Removing asks once first, with
  the names. Suggested by eggntoast, thank you!

## 1.19.0

- New: arrows beside "Back" on a member's page step to the previous or next online member, in the
  order the Members tab shows them (its sorting and filters). The tooltip names who comes next, and
  "4 of 23 online" says where you are. On an offline member's page both arrows are off. Suggested by
  eggntoast, thank you!

## 1.18.0

- New for addon authors: the global table `GuildyAPI` lets another addon change how names are shown
  in Guildy, for example nicknames you gave to guild members. Only the shown text changes; links,
  whispers, invites and saved data keep the real name. Contributed by 89pleasure, thank you!

## 1.17.0

- New: right-clicking a member offers "Remove from guild" (for officers who may remove them), so you no
  longer have to open each member's page to remove them. Guildy still asks before removing anyone.
- New: right-clicking a player outside the guild (in the chat or on their portrait) offers "Invite to
  guild". It opens a small box with "/ginvite Name": Ctrl+C, then Ctrl+V in the chat and Enter. The game
  blocks invites an addon fills in, so the last step stays yours.

## 1.16.0

- New: Guildy's creator has a "Guildy Creator" line in the tooltip.

## 1.15.0

- New: the Events tab shows event times in your own time zone, and you enter new events in it too. Where it
  differs from the server's, the server time stands beside it. Guild chat announcements and reminders stay
  in server time, since everyone reads those, and so does Blizzard's calendar.

## 1.14.0

- New: "Not mine" under Options > Members > "Characters on this account". A WTF folder copied from
  someone else's PC brings their characters along, and Guildy then announced them all as your twinks.
  "Not mine" takes such a character out, replaces the wrong list in the guild and sends the corrected
  ones. Logging in with the character adds it back.
- New: "Wrong?" beside the Family box on a member's page. Its tooltip explains where family links come
  from (your own characters, other Guildy users' lists, notes like "Alt, Name") and a click opens the
  options page that fixes them.
- Fixed: in controller mode Guildy took L1 and R1 for its tabs, and after every fight it took them again
  even with the window closed. That broke them for the game and for controller addons like Controller
  Forever. Guildy no longer binds L1 and R1; the tabs are reached with the cursor.
- Fixed: closing the guild window in controller mode could report Guildy for a blocked
  SetPreferredGamepadInteractTarget.
- Fixed: in controller mode a big guild froze for seconds after opening the window. Blizzard's hidden
  member list, which Guildy uses for notes, now only grows once you go to edit a note.

## 1.13.0

Basic controller support: Guildy now works with the game's built-in controller interface (turned on in
the game's options under Controller). This is a first batch: rearranging the layout, moving and resizing
the window and right-click menus still need the mouse.

- New: L1 and R1 switch between the bottom tabs while the guild window is open, as on Blizzard's own
  windows with tabs. They go back to their normal use when the window closes or combat starts.
- New: the cursor starts on the tab you're looking at when the window opens, usually Chat.
- New: dropdown menus (channel, sorting, class and rank filters, the time of an event, the options) open
  as the game's own menus: the cursor jumps in, Circle closes just the menu, and the cursor goes back to
  the button.
- New: the options window, confirmation dialogs, the title picker and the copy box take the cursor while
  they're open, and Circle closes just them.
- Fixed: buttons that use Blizzard's guild functions did nothing on Cross: closing the window, inviting,
  accepting or declining a community invite, editing the guild info and ranks, removing a member. They
  now work like with the mouse.
- Fixed: the cursor moved onto Blizzard's guild window hidden under Guildy, onto buttons and lists you
  couldn't see. It now only reaches what you see.
- Fixed: moving around went to the wrong place in several spots. Left and right now go along the bottom
  tabs, the toolbar and the column headings in the order shown (also after you rearrange columns), up
  from the tabs goes to the chat line and down from it back to the tabs, and list rows are reached at the
  member's name instead of a value inside the row.
- Fixed: a member's card flashed up for a moment and vanished when the cursor moved onto their row. It now
  stays while the cursor is on the row.
- Fixed: the cursor could get stuck on things that only work with the mouse: the window's resize corner,
  the chat's timeline bar and the character model on the member page. It now skips them; the day marks
  on the timeline can still be reached.

## 1.12.0

- New: with EllesmereUI installed, Guildy takes on its look. The window, its options, boxes, buttons,
  tabs, input fields, checkboxes and scroll bars follow your EllesmereUI theme and its accent color.
  Guildy appears in EllesmereUI's options under Blizzard Skins+ > Window Skins > Third-Party Addons,
  where you can switch this off. Without EllesmereUI nothing changes.

## 1.11.3

- Fixed: in guilds of around 1000 members, the game could still freeze every 10 to 15 seconds while you
  pointed at members with Guildy's window open. Blizzard's hidden member list behind Guildy rebuilt all
  of its rows whenever you pointed at a member, and every row also re-read its member on each roster
  update. In guilds over 200 members the list and its rows now stay idle. The list only rebuilds when
  you point at a member it doesn't know yet, such as someone who just joined.
- Fixed: in big guilds, the first time you pointed at a member could freeze the game while Blizzard's
  hidden list made a row for every member at once. It now fills up a few rows per frame, starting a
  second after the window opens, and stays filled while the window is open.
- Fixed: a profession specialization you just learned (such as Transmutation or Dragonscale) showed up
  nowhere until your next skill-up. Guildy now reads it from your spell book right away.
- `/guildy perf` now also lists frames that took longer than 100 ms, whoever spent the time, named by
  what Guildy did just before, and says when the time went to Lua's garbage collection.

## 1.11.2

- Fixed: in guilds of around 1000 members, the game still froze for a moment every few seconds while
  Guildy's window was open. Blizzard's hidden member list behind Guildy re-read and re-sorted every
  member on each roster update, and in a guild that big an update comes every second or two. In guilds
  over 200 members that list now stays idle. It refreshes once when you point at a member, and at most
  every 10 seconds after that.

## 1.11.1

- Fixed: in big guilds (several hundred members), the game stuttered while Guildy's window was open and
  lagged badly while moving it. Guildy now reads the roster with far less work, waits longer between
  reads the bigger the guild is (up to 10 seconds), and keeps Blizzard's hidden member list short in
  guilds over 200 members, so the game no longer redraws a row for every member on each roster update.
  While you move the window, Blizzard's hidden window behind it now follows once when you let go.

## 1.11.0

- New: an Events tab with your guild's calendar events. The picked event shows who signed up, in three
  columns for tanks, healers and damage (by the talents Guildy knows of them), and below them who is
  tentative, on standby, declined or out. Answer with one click: sign up or tentative, and withdraw
  again. Ranks who may edit the event set their own status the way Blizzard's calendar does.
- New: create guild events in Guildy's own form: name, type, date, time, description and lock. For
  dungeons and raids, pick from all of WoW Forever's dungeons with their picture and level range. These
  are real events of the game's calendar, so members without Guildy see and answer them there.
- New: edit and delete events in Guildy. Ranks who may edit an event right-click a name to set that
  player's status, make them a moderator, remove them or invite them to the group.
- New: tick the box in the form and Guildy announces the new event in guild chat. 30 minutes before an
  event starts, Guildy reminds you in your chat (unless you declined) and posts one reminder in guild
  chat for the whole guild, sent by one Guildy user. WoW Forever lets addons write in guild chat only
  while you press a key, so these lines go out with your next key press (moving, jumping). Both
  reminders can be switched off in the options.
- New: the Events tab glows while there is an event you have neither seen nor answered.
- New: hide profession cooldowns your guild does not track (Iron to Gold and the other transmutes) in
  the options, on the Professions page. They disappear from the member tooltip and the Professions
  tab; Guildy still reads and shares them.
- Changed: the tabs are ordered by use: Chat, Members, Events, Overview, Professions, Bank, Hall of
  Fame, Info & Log, Ranks, Blacklist.

## 1.10.2

- Fixed: with the game's gamepad interface, Guildy's entries in other players' right-click menus
  ("Add to Guildy blacklist", "Discard professions and read anew") broke the menu, and actions such as
  Interact or Set Focus stopped working. Guildy no longer adds entries to the game's menus while the
  gamepad interface is on.
- Fixed: with the gamepad interface, a right-click on a member in Guildy opened an empty menu at the edge
  of the screen. It now opens Guildy's own member menu (character page, whisper, invite, copy name,
  discard professions).
- Fixed: with the gamepad interface, opening Guildy's tabs took up to several seconds. They now open as
  fast as with mouse and keyboard.

## 1.10.1

- Fixed: guild chat lines written in Discord through the guild's Discord integration showed up in
  Guildy as "Former member". They now show the author with the Discord icon in front, like the game's
  own guild window: the character the Discord user last played, or their Discord name if no character
  is known.
- Fixed: Guildy could list a member with a profession they don't have, "via link" and without recipes.
  After you opened another member's recipe book, Guildy saved your own skill levels on that member each
  time one of your skills went up, and shared them with the guild. Your skill levels now stay on your
  own character.
- Fixed: "Discard professions and read anew" could not be reached from the member lists, since a
  right-click there opens the game's guild member menu. The entry is now at the bottom of that menu.
  Use it on members who show a profession they don't have; the next scan reads their professions anew.

## 1.10.0

- New: a Blacklist tab, shared with every Guildy user in your guild. Add players your guild should be
  warned about, of either faction: kill on sight, ninja looters, insults, scammers or other, with a short
  reason. Anyone can add a name and change its kind or reason with a click on it. Officers can remove any
  name; you can rename or remove the names you added yourself, as long as nobody else changed them. Only
  officers can add back a name an officer removed. Every change reaches the other Guildy users at once,
  and whoever was offline gets the list at their next login.
- New: when someone from the blacklist shows up near you, you target or hover them, they join your group,
  invite you, whisper you or open a trade, Guildy writes a warning in your chat and plays a sound (at most
  once every 5 minutes per player; you can switch it off in the options). Their tooltip shows why they
  are on the list.
- New: add a player from their right-click menu ("Add to Guildy blacklist") or with /guildy bl on your
  target. Guild members and your own characters can't be added, and only names a character can have
  (first and last name, letters only); Guildy writes them with capitals itself.
- Fixed: "Read online members" on the Professions tab turned off the game's sound effects for the whole
  scan, and if a fight started, the game stayed silent until the scan ended. Sound effects are now only
  off for the moment each recipe book is read, and come back right away when you are in combat.
- Fixed: an error ("Guildy tried to call a protected function") when the Info & Log tab showed the
  message of the day, for example inside a dungeon. Guildy now remembers the message of the day the game
  sends at login and when it changes.

## 1.9.10

- Fixed: when two people play on the same WoW account, Guildy showed all of its characters as one
  player's twinks, and the whole guild saw it that way. The Members tab of the options now has
  "Characters on this account": give each character its player (1, 2 or 3). Guildy sends the
  corrected twink lists to the guild right away, and they replace the wrong ones, also for guild
  members on older Guildy versions.
- New: an FAQ tab in the options, with answers to the questions that come up most: twinks under the
  wrong player, how Guildy finds twinks, why a member's gear or talents are empty, and what Guildy
  shares with your guild.

## 1.9.9

- Changed: Guildy now files your guild under its realm type (PvE, PvP, RP, RP-PvP or Hardcore) instead
  of the realm name, which the game no longer tells addons. Your guild's data moves over by itself the
  next time you log in with a character in that guild; nothing is lost.

## 1.9.8

- Fixed: if you install Guildy fresh after this week's WoW update, or join a guild Guildy hasn't seen
  before, the guild tabs stayed empty. The game no longer tells addons the realm name, and Guildy had
  nothing to file the new guild under. It now uses your server's number from the game instead.
  Guilds Guildy already knows are not affected.

## 1.9.7

- Fixed: since today's WoW update, the Hall of Fame and the other tabs could show your guild empty
  after logging in or a /reload. The game no longer tells addons the realm name, and Guildy looked for
  your guild under a name without it. It now finds your guild by its name, and anything it stored
  under the wrong name in the meantime moves back into your guild. Nothing was lost.
- Fixed: Lua errors in battlegrounds and instances when opening the guild window. The game hides the
  guild chat, communities and member details from addons there. Opening the guild window in a
  battleground or instance now shows Blizzard's own window, which still shows the guild chat. The
  Guildy tab on its right edge brings Guildy back for everything else.
- New: PvP ranks. The Hall of Fame's PvP table has a Rank column, and the character page shows the
  rank next to the name, both with Blizzard's gold rank badges and the game's rank titles, for example
  "(1) Private". Guildy reads your own rank, shares it with other Guildy users and reads it when you
  inspect a guild member nearby.

## 1.9.6

- New: the guild log on the Info & Log tab has filters (thanks for the idea!). All, Joined, Left,
  Invited and Ranks, each with its count, so you can see at a glance who left or who was invited. Every
  line has a colored mark: green for joins, blue for invites, gold and orange for promotions and
  demotions, red for leaving or being removed. The game only keeps the last 100 entries of the log.

## 1.9.5

- Changed: Guildy no longer posts in guild chat when a member reaches level 60 (thanks for the
  feedback: players want to announce it themselves). The banner still shows, only to you, and can be
  turned off under Customize (the cog) → General. Guilds will see the line until everyone has updated.

## 1.9.4

- Fixed: after changing ranks for a while, Blizzard's rank and notes panel could stop working for
  everyone until a reload (thanks for the detailed report!). Guildy re-opened that panel itself after
  Blizzard closed it during a rank change, and that blocked Blizzard's rank menu and note dialog. If
  the panel closes now, click the member again or use "Edit notes" on their page.
- If it still happens, type /guildy notedebug while it's broken and post the output: it now shows
  whether something blocked Blizzard's panel, and what.

## 1.9.3

- Fixed: clicking a member sometimes didn't open Blizzard's panel for their rank and notes (thanks for
  the report!). Clicking a name in Guildy's chat now opens it, as a click in the member list always did.
- New: an "Edit notes" button on the character page opens the panel for pages you reached another
  way, the member menu for example. When Blizzard's guild window can't show the member, it says why.
- Fixed: offline members' rank and notes panel didn't open when Blizzard's roster hid offline members.
  Guildy now has Blizzard's roster list them (takes effect after a /reload).

## 1.9.2

- Faster in big guilds (reported with 1000 members, thanks!). When another Guildy user logs in, dozens
  of records come in over a few seconds, and Guildy redrew the open tab for every one of them. It now
  redraws at most once a second while data comes in; receiving costs almost nothing.
- Roster updates are cheaper: when nothing visible changed, nothing is redrawn, and in a big guild
  Guildy reads the roster at most every few seconds (about every second with 100 members, every five
  with 1000).
- Fixed: in guilds of a few hundred members and more, the summary Guildy sends at login was too long to
  arrive, and everything Guildy wanted to send after it got stuck. It now goes out in parts that each
  fit, so big guilds sync again. Please update everyone: older versions understand the parts, but
  answer them with more than needed.

## 1.9.1

- New: the Members tab's Rank and Class filters can hide values. Right-click a rank, an "Alt" rank for
  example, to leave its members out and see everyone else. Hide as many as you like; the button then
  reads "not Alt". Right-click again to show it, "All" or Reset to clear. A left-click still shows only
  that rank or class.
- Fixed: Escape did not close Guildy's dropdown menus. It now closes the menu, and only the menu.

## 1.9.0

- New: the Bank tab has two pages, switched at the left of its toolbar. "Movements" is the tab as it
  was; "Contents" shows what lies in the bank's tabs. Each page keeps its own boxes and layout.
- Contents: every item once with its count, stacks, tabs and how much of it came in or went out in the
  chosen days, sortable and searchable, for all tabs or one. Or one tab as the game's grid, with the
  search lighting up what it finds. Beside it "Where it lies": the tabs and slots of the item you click.
- A click on a tab in the "Tabs" box shows its contents; a click on an item in the ledger shows where it
  lies now.
- The Contents page shows the gold in the bank above the list. With Auctionator or TSM installed, turn on
  "Auction house value" under Options, Bank, to see what the items would fetch, the bank's total value
  and an AH value column. The prices come from your own scans and are not shared.
- Fixed: buying a bank tab counted its price twice in "Withdrawn", the gold chart and the member list.
- Fixed: in a low window the last line of the "Guild bank" box ran into the box below.

## 1.8.3

- Fixed: Guildy cost CPU time every frame, even with its window closed (in AddonProfiler often the
  addon with the most time). The bodies Guildy keeps ready for the character page's 3D model stayed
  shown, invisibly, and the game animated and drew them all the time. They now wait hidden and show only
  on the character page; the frame rate goes up with it.
- New: `/guildy cpu` measures what the game itself charges Guildy per frame, the number AddonProfiler
  shows. Please add what it prints when you report stutter.

## 1.8.2

- Fixed: a Lua error on WoW Forever ("attempt to compare a secret string value" in Game/Stats.lua) when
  Guildy read a member while the game kept their character ID secret, in instances for example.
- Fixed: "Invite to group" did nothing but raise an error, since WoW Forever does not let addons invite.
  It now puts "/invite Name-Realm" in the chat box; press Enter to send the invite.
- Hall of Fame: "Gold from auctions" and "Most expensive auction sold" carry a note. WoW Forever counts
  both far too low (a Blizzard bug); Guildy shows them as the game reports them.

## 1.8.1

- New look for the member tooltip: Guildy's own dark panel with the gold border, like the item tooltips
  and the activity score. Race, class and talent tree as icons beside the name, online and zone, the
  facts with their labels in a column of their own, professions and cooldowns, each group set apart by a
  thin line. Lines stay on one line as long as there is room.
- The member tooltip now opens at the mouse. The other spots (beside the window, beside the row, the
  game's own) are still there under Options, General.
- Hall of Fame: a click on a member in the tables opens their character page, a right click the member
  menu, and the row under the mouse lights up as in the member list.
- The race icon also shows for members the game has not seen yet (from their shared gear) and for races
  beyond the classic ones.
- Fixed: the profession cooldowns listed every enchanting recipe as ready. Right after a cast the
  profession window reports the global cooldown for every recipe, and Guildy took it for a cooldown.
  Such recipes are forgotten once, and readings from older versions keep only the known cooldown crafts
  and cooldowns that really ran.
- Fixed: a member's own gear and talents go out again when someone holds a newer record of them.

## 1.8.0

- New: the character page shows each member's gear slot by slot: item with its random suffix ("of the
  Tiger"), enchantment ("no enchantment" in orange where the slot should have one) and item level as a
  bar. A tick on the bar marks "ready at": the middle item level of the guild's members at the same
  level, once at least five of them are known.
- Where the gear of others comes from: Guildy users in the guild share their own (only while "share my
  data" is on) and pass on what they know of others, and Guildy reads members you target or inspect
  nearby, as for the statistics. One player in the capital fills the page for everyone. Gear and talents
  travel in a new message, so members still on 1.7 or older see them only after updating. A member whose
  gear nobody has seen yet gets one clear message instead of empty rows.
- The character stands in its gear on the page, in front of the dressing room art of its race, turned
  with the mouse and zoomed with the wheel. Your own character and members nearby look as they are;
  other members show their race, sex and gear, with face and hair borrowed. For that Guildy needs a
  player of the member's sex to have been in sight once (target, group, nameplate, mouseover), even with
  the guild window closed, and keeps one body per race and sex your guild needs. For the other sex than
  yours the race portrait stands there until then, with a line saying so.
- New: "Upgrades from the guild" on the character page: up to five better pieces a guild member can
  craft for this member, each with the gain in big green, the crafter and whether they are online. A
  click on the crafter whispers them, and a piece's tooltip stands beside the one it would replace. A
  piece counts when it beats the worn one by 10 % for the member's talent spec, with Guildy's own stat
  weights per class and spec (feral cat or bear by the gear worn); while the spec is unknown it goes by
  the stats of the gear worn. The heading says which it is.
  Stamina alone makes no upgrade, except for tanks. Pieces of a lighter armour type than the one worn,
  pieces the member cannot wear yet and pieces that ask for a reputation, or for a profession or class
  the member lacks, are left out, and so are weapons, off hands, ranged, shirts and tabards for now. When
  nothing beats the gear, the box says so.
- Talents come from your own character, from members Guildy inspects nearby and from other Guildy
  users, the same way as the gear. On Forever Guildy reads the points per talent tree from the game's
  trait tree.
- New: profession specializations. Goblin or gnomish engineer, weapon-, armor-, sword-, hammer- or
  axesmith, dragonscale, elemental or tribal leatherworker: Guildy shows it after the name on the
  Professions tab, in the member tooltip and on the character page, and the profession's tooltip lists
  who has which. Your own comes from the game; for others Guildy reads it from their recipe book
  (engineering) or gets it from Guildy users. Forever has no alchemy or tailoring specializations.
- New: profession cooldowns. Transmutes (Forever's own included), Mooncloth and the Salt Shaker: Guildy
  reads your own and shares them while "share my data" is on, so the Professions tab shows who can
  transmute today. Nobody can read another player's cooldowns; where a member's book has such a craft
  and nobody shared it, Guildy says so.
- New: member since. Guildy remembers when each member joined and shows it in the member tooltip and on
  the character page; the Members tab has a sortable column for it ("Customize", then the + at the
  headings). The game keeps no join date: Guildy reads the guild's event log, which reaches back about a
  hundred events, and Guildy users share what they know. For a member who joined earlier Guildy counts
  from the day it first saw them and marks it with a +: at least that long.
- The activity score is measured in hours of play a week, whatever they are spent on: about 5 hours
  make Active, 15 Very active. Solo play counts as much as group play. A panel explains how a score is
  made (presence and playing per week and what fed them, which characters count, the period); it opens
  from the score tile on the character page, the activity column on the Members tab and the comings and
  goings in the overview.
- The character page's left card is ordered anew: the model in a gold frame, name, race, class, rank
  and zone on one line, member since and last online, the notes, the buttons at the bottom. The
  professions box takes only the room its rows need. The dungeon collection and the medals left the
  page; the dungeons stay in the Hall of Fame.
- The profession icons in the chat's member list are off unless you switch them on in the options.
- For checking: `/guildy gearshow`, `talentprobe`, `upgradeprobe`, `craftprobe`, `modeltest`, `cd` and
  `spec` print what Guildy knows or the game answers.
- Fixed: on the Professions tab a skill like 278/300 broke into two lines.

## 1.7.1

- New: a banner when a guild member reaches level 60. A dark band across the upper middle of the screen
  with a gold seal showing the 60, under it the name, large and in the class colour, with the game's
  level-up sound, whether or not Guildy's window is open. It works for every member, with or without
  Guildy. `/guildy ding` shows it for your own character.
- Guildy also says it in guild chat, once: of all Guildy users online only the one who notices first
  sends the line.
- Both can be switched off under Options, General.
- For this Guildy asks the game for the guild roster every 30 seconds, so the tabs are also more up to
  date than before.
- Fixed: the bank's ledger lists only the days chosen in the toolbar.

## 1.6.2

- Fixed: much of what Guildy users share with each other never arrived. The game lets an addon send ten
  messages in a row and then one a second, and drops the rest without a word; Guildy sent about three a
  second. After a login, when a member who knows little is offered statistics, professions and the bank
  at once, most of it was lost, the bank among it. Guildy now stays under the game's limit and sends
  again what the game refuses. Sharing takes a little longer and arrives.
- The guild bank goes ahead of statistics and professions in line.

## 1.6.1

- Fixed: a member who knew nothing of the guild bank yet never got it from the others. Guildy now offers
  the bank to everyone who has the Bank tab, also to members still on 1.6.0.

## 1.6.0

- New tab: Bank. Guildy reads the guild bank whenever you stand at a banker (gold, tabs, the money log
  and the log of every tab) and keeps what it read, so the ledger goes back further than the game's
  own. Everyone in the guild who uses Guildy sees the same: readings are shared like the professions.
  The tab shows the gold over 7, 30 or 90 days with marks at unusual movements, the ledger with filters,
  who gives and who takes, the largest deposits and withdrawals, the tabs and your own access.
- At a banker Guildy opens on the Bank tab by itself; the Bank options switch that off.
- Customize: Bank, Hall of Fame and Members are yours to arrange, with the same handles everywhere. The
  button stands in the title bar. Boxes are dragged to move them and sized at their corner, the x removes
  one, the + adds one, and the window grows with what you add instead of scrolling.
- Hall of Fame: each page has its own layout, and every box can stand on every page. A click on a single
  tile or title card while customizing changes that one. The options tab for the Hall of Fame is gone.
- Members: drag a heading to move its column, drag its right edge for the width, hide and show columns
  at the headings. The column checkboxes left the options.
- General options: a slider for the size of the window and its texts.
- Fixed: scanning the professions could store the recipe book of the member read before on the next
  member, whose real professions then disappeared and never came back. Guildy now only takes a book
  that belongs to the member it asked. Because wrong and right books cannot be told apart afterwards,
  everything read from other members' books is thrown away once with this version: start a scan on the
  Professions tab to read it anew. Until then the lists are thinner. What members share of themselves
  stays. Books read by members with an older Guildy are no longer accepted, so ask your guild to update.
- A right click on a member has "Discard professions and read anew" for a single member whose
  professions are wrong.

## 1.5.0

- The account view is gone: the side tab with all your characters and their professions had nothing to
  do with the guild, and addons made for it do that better. Twinks inside the guild stay as they are
  (family on the character page, folding in the member list, the shared activity score).
- Without a guild Guildy shows your communities.
- Guildy no longer remembers class, level, race and guild of your characters, only their names for the
  twinks; what it had stored is removed.

## 1.4.0

- Overview tab: a second view for the endgame, with a switch "Levelling | Endgame" in the toolbar. Guildy
  changes to it by itself once half of the active members are level 60; your own choice is kept, and the
  general options have it too ("Overview shows").
- The endgame view shows the activity of the guild, what it did this month against the last (raid and
  dungeon bosses, dungeons, quests, honorable kills, days online), the item levels of the level 60
  members, last online, comings and goings, and for every raid who has a kill and who is raid ready
  without one. A click on a bar, column or raid lists the members behind it.
- New: an activity score from 0 to 100 per player, a main and its twinks together. It counts the days
  online, kills and quests, and group play: raid bosses, dungeon bosses, dungeon runs and battlegrounds
  all go into the same pot, so raiding, dungeons or PvP alone can fill it. A player without a recent
  statistics reading has no score rather than a low one. The guild pulse is the average.
- Guildy now counts the days a member was seen online. The count starts with this version, so the score
  leaves the days out for the first week.
- Members tab: a column "Act." with the score.
- /guildy activity prints the pulse and how many players are in each band.

## 1.3.0

- Guildy now also speaks French, Spanish, Russian and Brazilian Portuguese. It follows the language of
  your game; the general options have a language choice for anyone who wants another one (changing it
  reloads the interface, the game keeps its language).
- The four new translations were written without a native speaker reading them. If a wording is odd
  or a term is not the one the game uses, please open an issue.
- Profession names from the game are recognised in every language Guildy has, whatever language Guildy
  itself is set to.
- /guildy shots all takes every view in every language at the smallest window size, for checking that
  the translations fit; /guildy shots stop ends it.

## 1.2.3

- Members tab: a rank filter takes the place of the group filter, and the group column is gone. Groups
  only existed for guilds that write "Main, <group>" into their notes; ranks every guild has.

## 1.2.2

- Blizzard's own guild window (Info tab, "Blizzard guild window") works again: its chat was empty and
  its frame reached across the screen, because Guildy keeps Blizzard's member list off screen and
  Blizzard's chat hangs on that list. The list is put back while Blizzard's window is shown. Thanks to
  albeva for reporting it.
- The tab on Blizzard's window that leads back to Guildy sits under Blizzard's own side tabs; on
  Forever it was hidden behind the fourth one.
- Communities: the side tab shows a mark while a community has something new, the same mark
  Blizzard's window shows: lines that came in while Guildy did not show that community, and what was
  already unread at the login.
- Hall of Fame: a title card nobody holds yet (no exalted reputation in the guild, no gold spent on
  talents) is shown with "nobody yet". The options counted and showed such a card, the page left it out.
- /guildy shots shows made-up character names, ranks, guild and community names, notes and chat while
  it runs, and sample values on the PvP page; /guildy shots anon switches that on and off by hand.

## 1.2.1

- Fixed the stutter with the chat open: showing the chat fetched the next page of history, which showed
  the chat again, until the whole history of the guild was loaded, and every page wrote all of it anew
  (in a guild with a long history: seconds of stutter and tens of megabytes of memory). Thanks to
  albeva for reporting it.
- The chat shows the newest 100 lines, like Blizzard's guild window, and 100 more each time you scroll
  to the top. A new line no longer makes Guildy read the whole history again.
- Lists only build and fill the rows in view. In a guild of 500 members the member list used to create
  7800 widgets when it opened and fill every row again on each roster update.
- Faster roster updates: the professions in guild notes are only worked out again when a note changed,
  twinks named in notes are found through an index of the names, and sorting no longer lowers every
  name once per comparison.
- The Hall of Fame reads your own statistics at most once a minute instead of on every visit.
- /guildy perf on, then /guildy perf: measures how long Guildy's own code runs and how much memory it
  asks for (events, each tab, roster scans, the chat). The report is the thing to attach when Guildy
  stutters for you. /guildy perf copy shows it for copying, /guildy perf off stops measuring.
- /guildy shots takes a screenshot of every view in front of a plain backdrop (for the gallery
  pictures); /guildy shots backdrop shows the backdrop alone.

## 1.2.0

- Customize Guildy: the cog left of the close button opens a window of its own beside Guildy's, so every
  change shows at once. Its tabs are named like Guildy's: General (where a member's tooltip stands: beside
  the window, beside the row, at the cursor or the game's own spot; resetting everything), Chat
  (professions as icons in the online list), Members (columns to show, twinks under their main, and how
  the list tells online from offline, each style with a preview), Hall of Fame and Professions (sharing
  your professions, moved here from the info tab).
- Hall of Fame editor in that window: per page, the tiles and the title cards on top are yours to pick,
  order and remove, drawn as the page shows them with the guild's real numbers. Tiles can show any
  statistic Guildy tracks, title cards any title of any page; a search narrows both lists, and "Restore
  defaults" brings a page back.
- Members: online members stand above offline ones, each under a header with its count; the options
  offer one list with greyed-out offline names or with a status dot instead. A member's tooltip now
  stands beside the window instead of over the list.
- Every tab is built on the same layout, so nothing moves when switching between them: one toolbar row
  in the same place (search or selection on the left, actions on the right), the same edges for all
  boxes, sidebars of one width, hints and counts in the toolbar, and one size for buttons,
  dropdowns and search fields. "Invite member", "Join a community" and "Edit ranks" moved into the
  toolbar; the member list's column header is the first row of its box.
- Account: the professions of your characters are tiles, one per profession with the best skill, its
  bar and the characters that have it (all of them in the tooltip).
- The window shows the installed version in its title bar. When a guild member already uses a newer
  release, it says so there and once in the chat.
- A profession a character unlearned leaves it: your own characters lose what is no longer in their
  skill list, and others keep at most their two newest primary professions.

## 1.1.1

- Hall of Fame: the general page shows the guild's epic items and need rolls instead of pets. The game
  leaves its "pets owned" statistic empty however many pets a character has; pets come back once
  Blizzard fixes it.

## 1.1.0

- Communities in Guildy: a side tab under the account tab shows your communities on the left (with the
  number of lines you have not seen yet), the chat of the selected one in the middle (channel switch,
  history, timeline and input like the guild chat) and its members on the right, online first; a click
  on a member whispers. Works without a guild too.
- The list shows each community with its icon, short name and member count. "Invite members" under the member
  list opens Blizzard's own invite dialog over Guildy: like the notes, picking a community in Guildy
  also picks it in Blizzard's window underneath, and the guild tabs pick the guild there again. Right clicks on a community or a member open
  Blizzard's own menus (leave the community, member options, notifications); favorites carry Blizzard's
  star and stand first; member notes show as an icon
  and in the member's tooltip.
- Joining a community in Guildy (Blizzard's "Join or create a community" does not work under Guildy):
  invitations stand first in the list and open a panel whose Accept and Decline click Blizzard's own
  buttons underneath; or paste an invite code: Guildy writes it as a link into the chat
  window, and a click there joins (the game allows joining only from its own links). Invite links
  clicked in Guildy's chat go the same way. "Create a community" opens Blizzard's own
  create dialog right from the panel.
- An empty guild roster for a moment (after leaving and joining a community) no longer empties every
  tab: Guildy keeps the last roster and asks the game again.
- Blizzard's own guild window opened from Guildy keeps its chat: Guildy no longer lets go of the chat
  stream Blizzard's window shows while it is open.
- Blizzard's own window, opened from Guildy (Info tab, member menu, joining a community), now has a
  Guildy tab on its right edge that brings Guildy back without closing it.

## 1.0.1

- Guild members under the mouse are read for the Hall of Fame by default now (statistics and gear,
  nearby, same limits as for the target), so it fills up faster. Also switched on once for existing
  installs; `/guildy statmouse` switches it off. If a session ever ends during such a read, Guildy
  switches it off again by itself.

## 1.0.0

Guildy now lives inside Blizzard's guild window, and notes, ranks and Blizzard's member menu come with it.

- J, the guild button of the micro menu and Escape open and close Blizzard's guild window as always;
  Guildy is drawn on top of it (Blizzard's window stays underneath, invisible). Guildy no longer puts
  its own key binding on J, and nothing opens in the background any more.
- Public and officer notes: clicking a member anywhere in Guildy also picks them in Blizzard's own
  member list (Forever saves notes only from there), and their character page shows Blizzard's own
  member panel next to Guildy's window: a click on its note opens Blizzard's note dialog.
- That panel and the note dialog take Guildy's look (dark boxes with a gold edge); rank changes happen
  in the panel's own rank menu, so Guildy's rank button on the character page and promote/demote in
  the member menu are gone.
- A right click on a member in Guildy's lists opens Blizzard's own guild member menu: its "Copy
  character name" copies straight to the clipboard (only Blizzard's code may do that on Forever). In
  combat Guildy's own menu comes as before.
- Invite, message of the day, guild info and the rank editor work from the first click (no "loaded
  once, click again" any more).
- "Blizzard guild window" in the Info tab shows Blizzard's own window until it is closed.
- Recipe search lists each recipe once: the first crafter (online first) and "+N" for the others; the
  tooltip names them all, a click opens a recipe book that can be opened (or whispers), a right click
  picks the crafter.
- Professions tab: column headings that don't fit the narrow list beside the read status are hidden.
- `/guildy` only says to press J: Blizzard's window must be opened by Blizzard's own code.

## 0.6.2

Hotfix for the members tab at the smallest window size.

- The filter bar fits again: the level and profession menus are gone (clicks on a level or a profession
  in the overview still filter and name the filter next to the count). A set class or group shows only
  its value, long group names are cut off, the full text is in the tooltip.
- The "x of y shown" count sits below the list instead of running into the officer note column.

## 0.6.0

Chat history, a character page for every member, twinks and groups from notes, and an account tab
for all your characters.

Chat
- The chat reaches back through the whole guild chat history, like Blizzard's window: scrolling up
  loads older messages from the server. Every line has its time, every day a divider.
- A timeline right of the chat: a mark per day and one for "new since your last login", click to jump,
  drag the thumb. A strip on top names the day you are reading, or says that older messages are loading
  or that the start is reached. With only a few lines it stays empty.
- "New since your last login" divider; a reload keeps it. A button at the bottom jumps back to the
  newest line and counts the lines below.
- The input shows the channel it sends to ("Guild:" / "Officers:"). Wider online list, so zones fit;
  slim gold scrollbar; menu buttons carry an arrow.
- Lines of members who left show their name when the game still knows it, else a grey "Former member".

Members
- Members are clickable the same way everywhere (chat names, online list, members and ranks tab): click
  opens the character page, right-click the menu, shift-click whispers.
- The member menu lists the ranks under "Set rank": one click sets that rank (several /gpromote or
  /gdemote steps in one click). "Copy name" shows the name selected for Ctrl+C. "Remove from guild" is
  red, last in the menu and always asks first.
- The character page is a hero card: portrait by race and gender, level, the Hall of Fame title and
  medals, notes, and for officers the rank menu, notes and removal. Next to it the family (twinks in
  this guild), kills, quests, deaths and item level with the place in the guild, the dungeon collection
  and the professions with their trainer caps. Opening the window again returns to the page.
- Twinks: Guildy users share the characters they have in the guild (only with sharing on); for others
  notes like "Alt, Name", "Twink of Name" or "Main: Name" connect the characters.
- Members tab: class icons, a group column (whatever follows "Main," in the note, e.g. "Main, Murloc
  Raid" or "Main, Friends", so every guild uses its own; twinks take their main's group), item level and
  the officer note (for those who may read it); the professions column is gone. Twinks hang under their
  main or fold into it ("Fold twinks"). Filters by group, "Without note" and "Without officer note" with
  counts show who still needs one.

Account
- New "Account" side tab under the guild tab: an overview of your account (characters, levels,
  professions, kills, quests, deaths and dungeon bosses together, your guilds), all your characters in
  any guild or none, and every profession of the account with its skill. A click on a character opens
  its page in account mode: the family shows all your characters, the open one highlighted. Guildy
  remembers your characters on this computer at each login and never sends them.
- Without a guild the account is the only tab; joining a guild brings the other tabs and the chat back.

Window
- Guildy always opens on the chat tab after a login or reload (within a session it remembers the tab)
  and plays Blizzard's open and close sounds.
- Resizing the window no longer jumps: the bottom right corner follows the cursor, the window stays
  within its bounds and the screen.
- Lists show their scroll bar only when there is something to scroll.
- `/guildy chatdebug` tells where the chat history goes missing.

## 0.5.1

Hotfix for reading online members.

- The results of a run can be closed with the X in their corner, so the recipe book comes back.
- Members whose professions Guildy knows are only read for those professions, not for every one.
- The first member of a run no longer stays without an answer: the first look waits longer and is tried
  once more. Members on your server come first, before others in your zone.
- The result rows fit the narrower column again.

## 0.5.0

The professions tab is rebuilt: professions on the left, their members in the middle, the recipe book of
the selected member on the right. Reading online members works per server.

- Professions: a rail with every profession, its members, how many are online and the best skill. One
  click shows its members, without scrolling through all professions.
- Members: online first, then the offline ones below a divider; filter all, online or with recipes.
  The skill is a bar with marks at the trainer caps, members at the cap of their rank are marked
  "trainer". The age of the data only shows when it isn't from today.
- Recipe book: the recipes of the selected member with their item icons, an own search and buttons to
  open the recipe book, whisper or invite. Shift-click links a recipe in chat.
- Recipe icons are the made items' icons, remembered whenever a recipe book is read. Open your own
  books once, or use `/guildy scanreset` and read online members again, to fill them in.
- Reading online members: only members on your current server answer, so members in your zone go
  first, then those on your server; silent members are skipped for an hour instead of a day.
- Members who run Guildy are not read, they share their recipes themselves.
- The game's sound effects are off while reading and come back afterwards, also after a reload.
- The status column shows one row per member with profession icons and recipe counts, a progress bar
  with the time left, combat pauses and slowdowns.
- `/guildy scanreset` reads every profession again.

## 0.4.0

The Hall of Fame gets a fifth page: PvP. The window now closes with its X in combat too.

- PvP: honorable kills, duels won and lost and battlegrounds played as guild totals, for all time,
  this month or last month, and title cards (Headhunter, Duel master, Front-line regular, Punching
  bag).
- PvP per member: honorable kills with a bar in the class color, duels won : lost as a green and red
  bar with the win rate, battlegrounds and honorable kills this month.
- Killing blows stay on General: Blizzard's statistic counts creatures too.
- The close button (X) works in combat. It used to do nothing until the fight was over; Escape
  already worked.

## 0.3.5

Hotfix: the Stockade is marked as not counted by Blizzard.

- Hall of Fame dungeons: WoW Forever does not count the Stockade in the statistics yet (neither
  Bazil Thredd nor dungeons entered go up). Its column is grey with a note in the tooltip until a
  member has a kill in it.

## 0.3.4

Hotfix: the dungeon progress shows every dungeon and raid by level.

- Hall of Fame dungeons: every dungeon and raid of Forever has its column, sorted by level (as on
  raidy.app), raids last, even before anybody cleared it. Each column is a small dungeon icon (a
  fitting game icon for the new Forever dungeons); the tooltip shows the name, the level range and the
  end bosses.
- A compact table that fits the smallest window: narrow columns grouped in level bands, the kill count
  as a small number at the check mark, a "cleared" count per member, your own row highlighted and the
  column under the mouse marked. Dungeons the game has no statistic for yet are grey, the new
  Forever dungeons have a green edge.
- From 100 kills the small number shows "99+"; hovering a cell shows member, dungeon and the exact
  count.
- The Guildy window is at least 1130 px wide (was 960), so the dungeon table shows every dungeon and
  raid; a smaller saved size grows on the next opening.
- Dalaran's two end bosses and the Scarlet Monastery's two wings count as one dungeon.
- Blizzard counts an Alliance character's Hall of Thanes end boss as Bazzalan (Ragefire Chasm). For
  the Alliance Guildy counts those kills as Hall of Thanes; Ragefire Chasm stays in the list without
  a statistic (the tooltip says why). For the Horde they stay Ragefire Chasm.

## 0.3.3

Hotfix: the equipment dots show every slot.

- Hall of Fame equipment: one dot per slot in the character window's order (armor, rings and
  trinkets, weapons), so members compare column by column. White, grey and legendary items get their
  own dots, an empty slot is a red ring, the off hand next to a two-hander a dim dot.
- Members whose equipment was read by an older Guildy version keep the old order (by quality) until
  they are read again.
- Smoother dots: Guildy brings its own round textures instead of the game's jagged ones (after
  updating, restart the game once; `/reload` is not enough for new textures).

## 0.3.2

Equipment and statistics of guild members nearby.

- Equipment read nearby is stored only when it is complete. Before, often only the first few items
  arrived and were stored (a too low item level, too few quality dots). Such incomplete entries are
  removed and read again; equipment that members share themselves stays.
- Reading guild members nearby works much farther away than before (no longer only within 28 yards).
- With mouseover reading (`/guildy statmouse`), the equipment is also read when the mouse has already
  moved on: hovering over the member once more within a minute is enough.
- Fix: no more Lua errors from Blizzard's achievement window while Guildy reads statistics.
- `/guildy statreset` lets Guildy read every member again right away (for testing).

## 0.3.1

Hotfix.

- Fix: leaving a dungeon group no longer throws a Lua error. Inside instances the names of other
  players are secret, and Guildy now leaves them alone (statistics reading and the invite suggestion).
- Member tooltips follow the mouse like normal tooltips instead of covering the names above the row.
- Hall of Fame: values and labels of the total tiles are centered vertically.

## 0.3.0

The Hall of Fame gets four pages: General, Economy, Dungeons and Reputation, with equipment.

- General: guild totals (now with mounts and pets) and title cards, plus an equipment table (average
  item level compared to the level with a bar, one dot per epic, rare and uncommon item, growth this
  month) and new titles (Best equipped, Stable master, Animal friend).
- Economy: gold earned and spent, auctions posted and bought, where the gold comes from (quests, loot,
  vendors, auction house) and where it goes (flights, postage, talent resets, barber), gold per member
  and gold titles (Bargain hunter, Frequent flyer, Undecided, ...).
- Dungeons: end bosses defeated, dungeons cleared, dungeon visits and deaths, titles (Dungeon veteran,
  Boss hunter, Cannon fodder) and the dungeon progress table.
- Reputation: factions met and at friendly, honored, revered or exalted, titles (Diplomat, Highly
  regarded, Welcome everywhere, Well connected) and reputation per member with one dot per faction.
- Guildy reads your equipment when you change it, and the equipment of guild members right after
  their statistics (same rules: target in inspect range, not in combat, once an hour), and shares it
  with the statistics. Older Guildy versions relay it but don't show it.
- `/guildy statshow` without a name shows your own character, now with the equipment.
- Tidier top bar: pages on the left, the period dropdown (all time, this month, last month) and "All
  statistics" / "Back" on the right, on every page. The member counts moved into the title's tooltip.
  In WoW Forever's launch month "this month" counts from the launch and "last month" is greyed out.
- Opening Guildy comes back to the tab that was open last (before: always the chat tab).
- Fix: resizing the window no longer jumps to the maximum size when the window was centered.

## 0.2.1

See who else uses Guildy, and more reliable statistics.

- Members tab shows which online members use Guildy and which version (green: same or newer, orange:
  older, "old": a Guildy before this version). Guildy users say hello on login.
- "online" is shown in green in the members list and tooltip.
- Statistics: answers that arrive in parts are read twice, and an answer without creature kills
  (level 10 and up) counts as incomplete and is asked again later instead of being stored.
- Optional: read statistics of guild members under the mouse (`/guildy statmouse`, off by default;
  switched off again automatically if a session ends during such a request).
- `/guildy statshow <name>` lists what Guildy knows about one member's statistics (for bug reports).
- Fix: reading the message of the day no longer triggers a blocked-action error on Forever.

## 0.2.0

Guild management without Blizzard's window, a Hall of Fame and a richer overview.

- Promote, demote and remove members right in Guildy (member details and member menu), with a
  confirmation before removing.
- Message of the day and guild info are edited in the Info tab, in Blizzard's own edit box shown
  inside Guildy. Preferred language and region of the guild are there too (guild master can change them).
- New Ranks tab: every rank with its permissions and members. The guild master edits ranks and
  permissions there in Blizzard's rank editor, opened right inside the tab.
- Only notes still open Blizzard's guild window (Forever saves notes only from Blizzard's own list).
- New Hall of Fame tab: guild totals, title cards (Slayer, Quest machine, Hogger's favourite, ...) and
  dungeon progress from Forever's character statistics, for all time, this month or last month; a click
  opens the guild ranking of any statistic. Guildy reads your own statistics and those of guild members
  you target nearby; Guildy users share theirs. Every statistic is kept for later features.
- Overview grows with the window: levels 1-60 stacked by class, highest known skill per profession,
  last-online activity, joins and departures of the last 30 days, and a class x level matrix. Clicks
  filter the members tab.
- Window minimum size 960 x 560.

## 0.1.0

First version.

- Replaces the default guild window: J opens Guildy, always on the guild chat (temporary key binding, Blizzard's
  code stays untouched).
- Chat with history, officer chat, join/leave lines and an online list with level, class colour, professions and zone.
- Members tab: search, filters (class, level, profession, online), sortable columns, details panel.
- Overview tab: census of the members active in the last 1 / 3 / 6 months or all, with class, level and profession
  bars; a click filters the members tab.
- Professions tab: recipe search, members per profession with skill, expandable recipe lists, Blizzard's recipe
  book from the menu.
- Profession data from your own windows, from other Guildy users (guild addon channel), from clicked profession
  links, from guild notes and from "Read online members".
- Invite member opens Blizzard's invite dialog with the target filled in and recent whisperers as suggestions;
  rank, notes and removal go through Blizzard's guild window (Forever reserves them for Blizzard's interface).
- Info & Log tab: message of the day, guild info, guild log, sharing switch.
- Guild emblem in the portrait, side tab in the style of Blizzard's profession window.
