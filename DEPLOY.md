# Deployment: GitHub und CurseForge

Ziel: Ein Git-Tag `v1.0.1` baut automatisch ein Zip, hängt es an ein GitHub-Release und lädt es auf
CurseForge hoch. Spieler installieren und aktualisieren das Addon dann über die **CurseForge-App**.

## 1. CurseForge-Projekt anlegen (einmalig)

1. Auf https://authors.curseforge.com einloggen → *Create Project* → Spiel *World of Warcraft*.
2. Name **Unbroken Guildmanager**, Kategorie z. B. *Guild*.
3. **Lizenz: GNU General Public License version 3 (GPLv3)**. Das ist Pflicht: Der Fork stammt von
   Guildy (GPL-3.0-or-later) ab und muss unter derselben Lizenz bleiben.
4. In der Beschreibung Guildy als Grundlage nennen, z. B.: *Based on Guildy by Conoar
   (https://github.com/svengabr/Guildy), GPL-3.0.* Den Quellcode verlinken:
   https://github.com/eagleffz/unbroken-guildmanager
5. Nach dem Anlegen die **Project ID** notieren (rechts in der Projektübersicht).

**Nicht** die Project ID von Guildy (1785901) verwenden: Das ist ein fremdes Projekt.

## 2. Schlüssel in GitHub hinterlegen (einmalig)

1. CurseForge: https://legacy.curseforge.com/account/api-tokens → neuen API-Token erzeugen.
2. GitHub-Repo → *Settings* → *Secrets and variables* → *Actions*:
   - **Secret** `CF_API_KEY` = der API-Token
   - **Variable** `CURSEFORGE_PROJECT_ID` = die Project ID aus Schritt 1
3. Optional in `UnbrokenGuildmanager.toc` die Zeile `## X-Curse-Project-ID: <ID>` ergänzen.

## 3. Release veröffentlichen

1. In `UnbrokenGuildmanager.toc` die Version erhöhen (`## Version: 1.0.1`) und in `CHANGELOG.md` oben
   einen Abschnitt `## 1.0.1` schreiben.
2. Committen und taggen:
   ```powershell
   git commit -am "Release 1.0.1"
   git tag v1.0.1
   git push origin main --tags
   ```
3. Der Workflow `.github/workflows/release.yml` (BigWigsMods/packager) baut das Zip
   `UnbrokenGuildmanager-v1.0.1.zip` nach den Regeln in `.pkgmeta`, legt ein GitHub-Release an und lädt,
   sobald `CURSEFORGE_PROJECT_ID` gesetzt ist, auf CurseForge hoch.
4. Release-Text ist nur der oberste Abschnitt der `CHANGELOG.md` (der Workflow schreibt ihn in
   `RELEASE_NOTES.md` und stellt `.pkgmeta` darauf um). Grund: GitHub nimmt höchstens 125 000 Zeichen
   Release-Text, die ganze CHANGELOG.md ist seit 1.43.0 länger. Deshalb gehört die neue Version immer
   **oben** in die CHANGELOG.md.

## 4. WoW Forever und die Spielversion auf CurseForge

Die TOC meldet `## Interface: 16001` (WoW Forever). Der Packager ordnet die Interface-Nummer einer
CurseForge-Spielversion zu. Kennt CurseForge 16001 nicht, schlägt nur der CurseForge-Upload fehl, das
GitHub-Release mit dem Zip entsteht trotzdem. Dann:

- das Zip aus dem GitHub-Release auf CurseForge **von Hand** hochladen (*Upload File*) und dort die
  passende Spielversion wählen, oder
- im Workflow beim Packager `-g <Spielversion>` ergänzen, sobald bekannt ist, unter welcher Version
  CurseForge WoW Forever führt.

## 5. Was im Zip landet

`.pkgmeta` lässt Entwicklerdateien weg (`.github`, `DEPLOY.md`, `.gitignore`). README, CHANGELOG,
NOTICE und **LICENSE bleiben im Paket**: Die GPL verlangt, dass jede weitergegebene Kopie den
Lizenztext enthält. Der Ordner im Zip heißt `UnbrokenGuildmanager` wie die TOC.

## Vor jedem Release prüfen

- Version in TOC und CHANGELOG gleich.
- LICENSE und NOTICE.md vorhanden; neue oder stark geänderte Dateien in NOTICE.md nachgetragen.
- Im Spiel getestet: `/reload` ohne Lua-Fehler, `/dkp demo` durchgespielt.
