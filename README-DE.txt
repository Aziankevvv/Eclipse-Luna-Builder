ECLIPSE LUNA ORBITAL — AUTONOMOUS BUILD SYSTEM 1.0
Tekkit SMP / Minecraft 1.12.2 / CC:Tweaked 1.89.2

Bauplan
-------
226 x 226 Bloecke Grundflaeche, 64 Bloecke hoch.
135248 Bloecke, 6360 Seelaternen, 16 Materialsorten.
Hauptkuppel 70 Bloecke, vier Seitenkuppeln je 56 Bloecke.
Aussenring, verglaste Gänge, schwarzer/goldener Casino-Boden,
dekorative Triebwerksgehaeuse, keine Baeume oder Pflanzen.
Die Casino-Etagen besitzen eine Deckenschicht / Luftschicht / Bodenschicht
y+28 / y+29 / y+30. 3372 freie Kabel-Zellen.
Statische, schwebende Station; keine echte Bewegung.
Keine Spielautomaten, Sauerstoffanlagen oder beweglichen Maschinen
enthalten. Sie werden spaeter eingebaut. Galacticraft-Sauerstoffversorgung
und Schleusen musst du vor Nutzung gesondert installieren und pruefen.
Lichtberechnung der Basis: mindestens 9 fuer ueberpruefte begehbare
Oberflaechen im konservativen Modell; serverseitige Spawnregeln koennen
abweichen. Pruefe im Spiel mit dem Licht-Overlay.

1. Was du brauchst
------------------
* 1 eigener Advanced Computer (Bau-Host), Ender Modem.
* 1 normaler oder Advanced Turtle, Ender Modem als Upgrade.
  Keine Mining- oder Crafty-Turtle notwendig; sie graebt NICHT.
* Optional ein Advanced Monitor am Host (direkt oder per Wired Modem).
* 4 GPS-Computer + je ein Ender Modem, sofern kein funktionierendes,
  vertrauenswuerdiges GPS-Netzwerk in derselben Dimension vorhanden ist.
* 16 separate Material-Ausgabekisten sowie eine Fuel-Kiste.
  Normale, Trapped oder Iron Chests (z.B. Crystal) werden akzeptiert.
  Grosse Vorratslager koennen jede Ausgabekiste ueber Hopper/Pipes fuellen.
  Keine gemischten Items. Oben freier Zugang; keine Modems daran noetig.
  Black Hole Controller oder Energy Condenser ggf. als Vorrat hinter den
  Kisten einsetzen, nicht direkt von Turtle ansaugen lassen.
* Alle Ressourcen laut CSV + 5% Reserve, und Fuel (Kohle/Kohleblock).
  Grobe Planroute: rund 780000+ Bewegungen, also ca. 10000+ Kohle
  bei 80 Bewegungseinheiten pro Kohle, falls Fuel aktiviert ist.
  Reserve einplanen bzw. Kiste nachfuellen.
* Claim-Rechte und geladene Chunks. Host, GPS, Lager und jeweilige
  Turtle-Chunks muessen geladen sein. Kein automatischer Chunk-Loader.

2. Ursprung (F3-Koordinaten) waehlen
----------------------------------
X Y Z = linke/nordwestliche untere Ecke des gesamten Bauplans.
Der Bau erstreckt sich X bis X+225, Z bis Z+225, Y bis Y+63.
Die Turtle braucht oberhalb noch Platz. Y zwischen 1 und 190.
Waehle einen freien Bereich ueber dem Mondboden, keine bestehende Basis.
Beispiel: X=1000 Y=100 Z=2000.
Dies ist nur ein Beispiel: an deine echten Koordinaten anpassen!
Die ganze Quaderregion muss frei sein; auch westlich davon den
Service-Flugweg freihalten. Er ist der sichere Abstieg zum Lager
(X-4) von Y+1 bis Y+64, entlang der gesamten Z-Ausdehnung.
Keine Bloecke in zukuenftige Flugwege stellen.
Die Turtle prueft vorhandene Zielbloecke und stoppt bei falschen
Bloecken/Bewegungshindernissen statt sie abzubauen.

3. Lager aufstellen (genaue Reihenfolge)
--------------------------------------
Jede Kiste auf X-4 und Y des Ursprungs. Abstand von zwei Bloecken in Z:
Kiste 01 Z+0, 02 Z+2, ..., 16 Z+30, Fuel Z+32.
Lager-Positionen.txt und CSV enthalten genaue IDs, Farben und Mengen.
Die Liste ist NICHT alphabetisch nach deutschen Namen! Befuelle exakt
nach Slotnummer in Lager-Positionen.txt.
Fuelle stets nur die vorgesehene Sorte. Bei fehlenden Bloecken haelt
die Turtle sicher an. Die grossen Mengen in externen Vorratslagern
bereithalten und automatisch nachfuellen, sofern moeglich.
Beispiel: erste Kiste 996 100 2000, Fuel-Kiste 996 100 2032.
Turtle zu Beginn exakt auf die Fuel-Kiste setzen:
X-4 Y+1 Z+32 (Beispiel 996 101 2032).
Bei aktivierter Fuel-Pflicht Turtle vor Start manuell etwas auftanken
(z.B. Kohle einlegen, "refuel all"), anschliessend alle 16 Slots leeren.
Diese Kiste darf leer sein NUR wenn Fuel im Server deaktiviert ist.

4. GPS aufbauen und testen
-------------------------
Vier Computer in derselben Monddimension, nicht alle in einer Ebene,
jeder mit Wireless/Ender Modem. Fuer 226 Bloecke Ender Modems bevorzugen.
Beispielpositionen fuer den Beispiel-Ursprung:
GPS1 990 105 1990
GPS2 990 105 2070
GPS3 980 105 2010
GPS4 985 120 2040
F3-Koordinaten des JEWEILIGEN GPS-Computers verwenden, nicht des Spielers.
Diese sind nur Beispiele! Halte die GPS-Computer ausserhalb der Station
und des Servicewegs. GPS-Hosts muessen geladen sein. Keine konkurrierenden
GPS-Netze aus anderen Dimensionen auf demselben Funknetz verwenden.
Auf jedem GPS-Computer:
    edit startup.lua
    shell.run("gps","host","990","105","1990")
Je nach GPS-Computer die drei echten Koordinaten einsetzen, speichern
(Ctrl, Save, Exit) und reboot. Wenn gefragt, Modem auswaehlen.
Auf der leeren Turtle:
    gps locate
Das muss exakt die drei F3-Turtle-Koordinaten liefern. Erst dann weiter.

5. Programme installieren
------------------------
Die Dateien in Host/ und Turtle/ sind jeweils eigenstaendig. Keine
zusaetzliche Blueprint-Datei und kein Python/Bridge erforderlich.
Die Turtle-Datei enthaelt den kompletten Blockplan bereits.
Auf dem dedizierten Host benoetigst du:
    luna_host.lua
    startup.lua (aus dem Ordner Host)
Auf der Bau-Turtle benoetigst du:
    luna_worker.lua
    startup.lua (aus dem Ordner Turtle)
Verwende einen frischen Computer/Turtle mit ausreichend internem
Speicher. Die Turtle-Lua ist unter 450 KB. NICHT die Startup-Dateien
miteinander vertauschen. NICHT auf deinem CC-ME-Host installieren.
Installation z.B. per autorisiertem Minecraft-Dateitransfer oder ueber
dein GitHub-Repository und wget mit echten Raw-URLs. ZIP vorher entpacken.
Wenn du Serverdateizugriff hast, kannst du die Dateien direkt ins
jeweilige Computer-Verzeichnis kopieren. Keine bestehenden Computer-
Daten ueberschreiben.
Die .schematic ist eine alternative visuelle Vorlage fuer Schematica;
sie wird NICHT auf die Turtle geladen.

6. Einmalig paaren / einrichten
-------------------------------
Zuerst auf Host UND Turtle den Befehl "id" eingeben und IDs notieren.
Beispiel Host 7000 und Turtle 7001. Ersetze beide durch deine IDs.

Auf Host:
    luna_host setup 7001

Auf Turtle, direkt ueber Fuel-Kiste:
    luna_worker setup 1000 100 2000 7000
Dabei die echten Ursprung-Koordinaten und die Host-ID einsetzen.
Der Worker validiert den ganzen Plan, GPS und Startposition.
Die Einrichtung darf nicht erneut fuer ein laufendes Projekt gemacht
werden. Beide Checkpoint-Dateien duerfen NICHT geloescht werden.

Auf Turtle:
    reboot

Auf Host:
    reboot

Host zeigt CONNECTED sowie Buttons/Shortcuts:
    S = START / RESUME
    P = PAUSE
    R = REFRESH
Auf dem Advanced-Monitor ist auch Touch moeglich.
Die Turtle startet nach S mit dem ersten Bauabschnitt.
Ein Monitor ist optional: alles wird auch am Computer selbst gezeigt.
Achte waehrend eines Tests einzelner Bloecke auf GPS, Material und
die exakte Orientierung der Quarzsaeulen. Pausiere bei Unstimmigkeiten.

7. Verhalten nach Neustart / Probleme
-------------------------------------
Nach einem normalen Serverneustart starten beide startup.lua automatisch
wieder, sobald ihre Chunks geladen sind und die Computer anlaufen.
Die Turtle merkt sich das Projekt, Ursprung, Startposition, zuletzt
bestaetigten Block, naechsten Planindex und zuletzt bekannte Position.
Sie bestimmt beim Wiederanlauf die tatsaechliche Position per GPS,
kalibriert die Bewegungsrichtung und checkt den Zielblock erneut.
Auch wenn der Server mitten zwischen Platzierung und Speicherung
abschaltet, wird ein schon korrekt platzierter Block nur bestaetigt.
Zwei wechselnde Pruefsummen-Checkpoint-Dateien, kein Blind-Neustart.
Der Host zeigt seinen zuletzt gesicherten Stand und aktualisiert sich
wieder vom Worker. Turtle ist die massgebliche Fortschrittsquelle.
Host/Worker muessen nicht gleichzeitig booten; regelmaessiger Status.
Bei absichtlich PAUSED oder BLOCKED erfolgt kein unkontrollierter
Weiterbau. Fehler beheben, am Host S druecken.
Bei "GPS unavailable": GPS-Hosts laden und gps locate testen.
Bei "Missing stock": entsprechende Kiste nachfuellen.
Bei "Wrong material": Kiste korrigieren, falsche Items aus Turtle-Slot
entfernen, danach S. Bei unerwartetem Block: manuell pruefen, nicht die
Turtle versetzen oder den Plan aendern.
Bei "Fuel": manuell auftanken, falls der Weg zur Fuel-Kiste nicht reicht.
Vor jeder weiteren Bewegung nie die Turtle abbauen/verschieben.
Wenn der Server den Weltstand UND Computerdateien unterschiedlich
zurueckrollt, ist keine Software in der Lage, das vollstaendig automatisch
zu garantieren. Bei einem Server-Rollback zuerst manuell kontrollieren,
ob der bereits bestaetigte Bauabschnitt und die Checkpoints zusammenpassen.
luna_worker status oder luna_host status am jeweiligen Shell-Prompt
zeigen den gespeicherten Stand. Vorher mit Ctrl+T die laufende App beenden,
nachher reboot. Stoppen allein ist keine absichtliche Pause; nutze P.

8. Was getestet wurde
---------------------
Lua-Syntax, Checksumme, alle 135248 Blockpositionen des exportierten Plans,
vollstaendiger simulierter Bau mit 135248 eindeutigen Placement-Aktionen;
Neustart mitten nach Placement vor Checkpoint, GPS-Richtungsaenderung,
Beschaedigung der neuesten Checkpoint-Kopie, falscher Block, Materialmangel
und Wiederaufnahme erfolgreich in lokaler Simulation.
Die .schematic wurde unabhaengig zurueckgelesen und gegen alle Bloecke
verglichen. Kein echter Tekkit-SMP-Serverlauf. GPS, Claim-Rechte,
Sauerstoff, Chunk-Loader und Chest-Transfer musst du im Spiel testen.
Ein einzelner Turtle-Bau mit dieser Groesse benoetigt viele Stunden;
die tatsaechliche Dauer haengt von Bewegung, Platzierung, Speicher und
Lagertransfer auf deinem Server ab.
