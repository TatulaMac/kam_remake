# KaM Remake pro macOS (Apple Silicon) – návod

Nativní arm64 verze KaM Remake (r16437) pro macOS 27. Herní data **nejsou** součástí aplikace.
Hotovou aplikaci stáhneš na GitHubu v sekci **Releases** (soubor `KaM-Remake-r<rev>-arm64.dmg`).

Cesty níže platí pro git checkout (skripty v `macos/scripts`, výstup v `macos/dist`). V původní pracovní
složce projektu jsou stejné skripty ve `scripts/` a výstup v `dist/`.

## Spuštění
1. Z dmg přetáhni *KaM Remake* do Aplikací, nebo otevři vlastní sestavení `macos/dist/KaM Remake.app`.
   Aplikace je podepsaná jen lokálně: první spuštění přes Nastavení → Soukromí a zabezpečení → „Přesto otevřít“.
2. Při prvním spuštění se objeví okno pro výběr složky – vyber složku **KaM Remake** s herními daty
   (obsahuje `data`, `Campaigns`, `Maps`, `MapsMP`, `Music`). Volba se uloží do
   `~/Library/Application Support/KaM Remake/GameDir.txt` (smazáním souboru se okno ukáže znovu).
3. Nastavení a uložené hry jsou v `~/My Games/Knights and Merchants Remake/`, logy ve složce `Logs` v herní složce.

## Herní data
Oficiální instalátor (Windows) z https://www.kamremake.com/download/ rozbalíš bez Windows:
```
innoextract -s -d /tmp/kam KaM-Remake-Beta-r16397.exe
mv /tmp/kam/app ~/Games/KaM\ Remake
```
(`innoextract` je z Homebrew: `brew install innoextract`.) Složka musí být zapisovatelná.

## Sestavení ze zdrojáků
Potřeba: Mac s Apple Silicon, Xcode nebo Command Line Tools, Homebrew (`brew install fpc` – jen pro první
sestavení překladače; knihovny OpenAL Soft / ogg / vorbis doinstaluje `setup-toolchain.sh`).
```
git clone --branch macos-arm64 --filter=blob:none https://github.com/TatulaMac/kam_remake.git
cd kam_remake
macos/scripts/setup-toolchain.sh   # jen poprvé, ~25 min, toolchain do ~/kam-toolchain (cesta bez mezer)
macos/scripts/build.sh             # překlad, ~35 s (submodul PascalScript stáhne a opraví sám)
macos/scripts/bundle.sh nobuild    # zabalení do macos/dist/KaM Remake.app (bez nobuild nejdřív přeloží)
macos/scripts/dmg.sh               # macos/dist/KaM-Remake-r<rev>-arm64.dmg (přeloží, zabalí, udělá dmg)
```
`dmg.sh nobuild` jen znovu zabalí existující `.app` – nový překlad do něj nedostane.

## Druhý Mac (LAN multiplayer)
- Pošli mu `KaM-Remake-r<rev>-arm64.dmg` (AirDrop apod.). Návod je v dmg v souboru „Read me first.txt“:
  přetáhnout do Applications, při prvním spuštění odblokovat v Nastavení → Soukromí a zabezpečení → „Přesto otevřít“.
- Herní data zkopíruj z tohoto Macu (celou složku `KaM Remake`, 1,1 GB), na druhém Macu ji vyber v okně.
- Oba Macy na stejné Wi-Fi, povolit „místní síť“, když se macOS zeptá. Jeden dá „Vytvořit server“, druhý ho najde v seznamu.
  Když ho nenajde: v lobby hostitele je vidět jeho adresa (např. `192.168.1.20 : 56789`), druhý ji zadá ručně
  v okně „Najít“ (IP + port 56789). Pozor, firewall v macOS musí hru pustit (Nastavení → Síť → Firewall).
- Dedikovaný server (konzole, volitelně): `lazbuild … KaM_DedicatedServer_macOS.lpi` → `src/kam_remake/build/macos-ds/`.
Pro ladění bez .app: `KAM_GAME_DIR="<cesta k datům>" src/kam_remake/build/macos/KaM_Remake`

- Uložení v multiplayeru: když kdokoli uloží, ostatní hráči s touto verzí uloží stejnou hru pod stejným jménem
  (v chatu se objeví zelená zpráva „Hra uložena jako: …“). Hru pak jde načíst a hostovat z kteréhokoli Macu.

## Upscalované textury (AI, jen v macOS verzi)
- Nastavení → Grafika → „Upscalované textury“. Po zaškrtnutí se objeví okno, že je potřeba hru restartovat.
- Při dalším spuštění se ukáže okno „Upscale textur“ s průběhem (soubor dat, ukazatel, odhad času) a všechny
  textury se jednou zvětší 2× (AI Real-ESRGAN, přibalený v aplikaci; na tomto Macu
  trvá první zvětšení asi 5–6 minut, hlavně jednotky). Pak se už jen načítají z
  `~/Library/Application Support/KaM Remake/hd/` (asi 1–2 GB).
- Se zapnutými texturami hra kreslí v plném Retina rozlišení. Přiblížení zůstává max 100 %.
- Vypnutí: odškrtnout a restartovat. Smazání cache: smazat složku `hd` (při dalším zapnutí se vytvoří znovu).
- Nastavení → Grafika → „Vyhlazené písmo“: stejným způsobem vyhladí herní písmo (první spuštění jen pár sekund,
  soubor `SmoothFonts.txt`). Obě volby jsou nezávislé a obě zapínají Retina vykreslování.
- Když AI nefunguje, použije se vestavěné zvětšení a vznikne soubor `hd/engine-failed.txt` (smazáním se AI zkusí znovu).

## Vztah k původnímu KaM Remake
- Engine (kód hry) je náš: zdrojáky KaM Remake r16397 + úpravy pro Mac (commity ve větvi `macos-arm64`). Ze staženého
  balíčku KaM Remake se používá jen obsah: `data/`, mapy, kampaně, hudba… (stejná verze jako engine).
- Nová verze KaM Remake = převést naše patche na nové zdrojáky, přeložit a vyměnit složku s daty. Jen přepsat
  data nestačí (uložené hry, mapy i síťový protokol jsou svázané s verzí).

## Co nefunguje / omezení
- Videa (intro) se nepřehrávají, HTTPS je vypnuté (hra používá HTTP).
- Aplikace vyžaduje macOS 27 (knihovny z Homebrew). Podepsaná jen lokálně (ad-hoc), na jiný Mac je potřeba
  po zkopírování spustit `xattr -cr "KaM Remake.app"`.
- Multiplayer po LAN funguje (ověřeno mezi dvěma Macy).
- Přezdívka, název serveru a heslo jdou psát jen bez diakritiky (stejně jako ve Windows verzi), jinde diakritika funguje.
