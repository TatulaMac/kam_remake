# KaM Remake pro iPhone / iPad – návod

Hra běží nativně (bez emulace) na iPhonu a iPadu s iOS 26 nebo novějším. Herní data se do aplikace **nepřibalují** –
nakopíruješ do ní svoje vlastní.

> Stav: funguje na iPhonu 12 s iOS 27.3 (podpis zdarma s Apple ID) a v Simulatoru (iPhone i iPad). Na skutečném iPadu
> zatím nevyzkoušeno. S HD grafikou čti [upozornění na paměť](#hd-pamet) v kapitole 9.

Hru si můžeš sestavit na Macu (kapitoly 1 až 3), nebo bez Macu nainstalovat nepodepsanou `.ipa` (kapitola 10).
Příkazy se spouštějí ve složce repozitáře (`cd kam_remake`).

## 1. Sestavení na Macu (Terminál)

Potřeba: Mac s Apple Silicon, Xcode 27 (s platformou iOS), Command Line Tools (`xcode-select --install`)
a Homebrew. Stačí Apple ID zdarma.

Zdrojové kódy a pomocné programy:

```bash
brew install fpc cmake ninja
```

```bash
git clone --branch ios-arm64 --filter=blob:none https://github.com/TatulaMac/kam_remake.git
```

```bash
cd kam_remake
```

Překladač Free Pascal (jednou; uloží se do `~/kam-toolchain`, pro macOS i iOS verzi společný):

```bash
macos/scripts/setup-toolchain.sh
```

Doplnění pro iOS a knihovny (jednou, pak už jen když se něco změní):

```bash
ios/scripts/setup-ios-toolchain.sh all
```

```bash
ios/scripts/build-deps.sh all
```

Engine (pro Simulator `sim`, pro iPhone `device`):

```bash
ios/scripts/build-engine.sh sim
```

Aplikace pro Simulator:

```bash
ios/scripts/build-app.sh sim
```

Výsledek: `ios/build/app/sim/KaM Remake.app`. Logy jsou ve složce `ios/logs/`.

## 2. Vyzkoušení v Simulatoru

1. Spusť Simulator (Xcode → Open Developer Tool → Simulator) a vyber iPhone.
2. Nainstaluj aplikaci: přetáhni `ios/build/app/sim/KaM Remake.app` do okna Simulatoru.
3. První spuštění ukáže hlášku „Game data not found" a cestu ke složce aplikace.
4. Do té složky nakopíruj ze své hry složky **data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials**
   (stejná verze jako hra: r16397, instalátor na [kamremake.com](https://www.kamremake.com/download/)).
5. Aplikaci zavři a spusť znovu → hlavní menu.

## 3. Instalace na vlastní iPhone (Apple ID zdarma)

Jednou předem:
- Xcode → Settings → Accounts: přihlas svoje Apple ID.
- Vedle souboru `ios/Signing.xcconfig` vytvoř soubor `ios/Local.xcconfig` s těmito dvěma řádky (na GitHub se neposílá):

  ```
  DEVELOPMENT_TEAM = ABCDE12345
  KAM_BUNDLE_ID = cz.tvojejmeno.kamremake
  ```

  První je Team ID (10 znaků) tvého „Personal Team". Druhý je jméno aplikace, které musí být na světě jedinečné:
  jednou si ho zvol a **už ho neměň**, jinak by se nainstalovala druhá, prázdná aplikace.
- iPhone připoj kabelem, odemkni, potvrď **Důvěřovat tomuto počítači**.
- iPhone: Nastavení → Soukromí a zabezpečení → **Režim pro vývojáře** → zapnout (iPhone se restartuje).
  Volba se objeví až poté, co byl iPhone připojený k Macu s Xcode.

Sestavení, instalace a spuštění (iPhone připojený a odemčený):

```bash
ios/scripts/install-device.sh --build
```

Herní data (jen poprvé, ~1 GB, asi minuta):

```bash
ios/scripts/copy-data-device.sh "$HOME/Games/KaM Remake"
```

(Jde to i ručně: Finder → iPhone → Soubory → přetáhnout složky na „KaM Remake".)

Při **prvním** spuštění iOS hlásí „nedůvěryhodný vývojář". Na iPhonu: Nastavení → Obecné →
**Správa VPN a zařízení** → Vývojářská aplikace → tvoje Apple ID → **Důvěřovat**. Pak spusť znovu.

## 4. Obnova každých 7 dní

S Apple ID zdarma platí podpis 7 dní (datum vypíše skript: „signature valid until"). Potom se hra nespustí –
data ani uložené hry se neztratí. Připoj iPhone, odemkni a spusť znovu:

```bash
ios/scripts/install-device.sh --build
```

## 5. iPhone člena rodiny (bez vlastního vývojářského účtu)

Instaluje se z tvého Macu pod tvým Apple ID, druhý iPhone žádný účet nepotřebuje.

1. Připoj jeho iPhone kabelem, odemkni, potvrď **Důvěřovat tomuto počítači**.
2. Na jeho iPhonu zapni **Režim pro vývojáře** (Nastavení → Soukromí a zabezpečení), iPhone se restartuje.
3. Na Macu zjisti název nebo UDID: `xcrun devicectl list devices`.
4. Sestav a nainstaluj pro tento iPhone (zaregistruje ho do tvého týmu):

```bash
ios/scripts/install-device.sh --build "Druhý iPhone"
```

5. Nahraj herní data:

```bash
ios/scripts/copy-data-device.sh "$HOME/Games/KaM Remake" "Druhý iPhone"
```

6. Na jeho iPhonu: Správa VPN a zařízení → Důvěřovat (jako u tebe), spustit.

Platí stejných 7 dní, obnova = krok 4 s připojeným iPhonem. Omezení zdarma: max. 3 vlastní aplikace na zařízení,
omezený počet nových zařízení / App ID za týden. Placený účet (99 USD/rok) = podpis na rok, TestFlight bez Macu.

## 6. Ovládání dotykem

| Gesto | Akce |
|---|---|
| klepnutí | levé tlačítko myši (výběr, tlačítka) |
| podržení prstu | pravé tlačítko myši |
| tah jedním prstem po mapě | posun mapy |
| roztažení / stažení dvěma prsty | přiblížení / oddálení (ke středu obrazovky, max. 100 %) |
| klepnutí třemi prsty najednou | velikost rozhraní (75–150 %) |
| klepnutí do textového pole | klávesnice; ✓ ji zavře |

Připojená klávesnice (Bluetooth / Magic Keyboard) funguje včetně herních zkratek.
Když aplikaci opustíš (Plocha, hovor…), hra se pozastaví a po návratu sama pokračuje.
Během hry displej nezhasíná.

## 7. Kde jsou uložené hry a nastavení

Ve složce aplikace vedle herních dat: `Saves/`, `KaM Remake Settings.xml`, logy v `Logs/`.
Na iPhonu: aplikace Soubory → Na mém iPhonu → KaM Remake; na Macu: Finder → iPhone → Soubory.

## 8. Hra po síti s Macem (multiplayer)

iOS i macOS verze jsou ze stejného zdrojového kódu a domluví se spolu. Hry v síti se **nevyhledávají samy**,
adresu je potřeba zadat ručně (stejně jako na Macu):

1. Na Macu (nebo jiném počítači) vytvoř hru: Multiplayer → **Create Server**. Adresa Macu se ukáže nahoře
   v lobby (např. `192.168.1.20 : 56789`).
2. Na iPhonu: Multiplayer → **Find Server by IP** → do „Address" napiš adresu Macu, Port 56789, Room 0 → Connect.
3. Při prvním připojení se iPhone zeptá na **přístup k místní síti** → Povolit. (Když omylem zakážeš:
   Nastavení → Aplikace → KaM Remake → Místní síť.)
4. Mac se může zeptat, jestli povolit příchozí spojení pro KaM Remake → Povolit.

iPhone i Mac musí být ve stejné Wi-Fi. Veřejné internetové servery v seznamu fungují také.

**Při sestavování:** obě verze musí mít stejnou verzi hry. Skript `build-engine.sh` upozorní, když má macOS
projekt novější změny než iOS verze. Po úpravě macOS verze je tedy potřeba sestavit znovu i iOS verzi
(`ios/scripts/install-device.sh --build` s `KAM_ENGINE=1`).

## 9. Vylepšená (HD) grafika z Macu

iPhone grafiku sám nezvětšuje, používá hotové soubory z macOS verze (složka
`~/Library/Application Support/KaM Remake/hd`, vzniknou na Macu se zapnutou „Upscaled textures" / „Smoothed font").
Normální grafika zůstává, HD je ve vlastní složce `hd` vedle herních dat.

1. Nakopíruj HD soubory do iPhonu (jednou, ~1 GB; znovu jen když je Mac vytvoří nově):

```bash
ios/scripts/copy-hd-device.sh
```

2. Zapni: v nastavení hry (Options → Graphics → Upscaled textures / Smoothed font), **nebo** v Nastavení iPhonu →
   KaM Remake → Vylepšená grafika (HD) / Vyhlazené písmo.
3. Hru restartuj: přepínač aplikací → hru zavřít (táhnout nahoru) → spustit znovu.

- Hra si podle paměti iPhonu sama vybere, které části dá v HD (písmo, rozhraní, terén, budovy, stromy, jednotky –
  v tomto pořadí). Co se nevejde, zůstane normální. Na iPhonu 12 (4 GB RAM) se nevejdou HD budovy a jednotky
  (jednotky samy by potřebovaly ~2 GB).
- Když se hra s HD nespustí (spadne), při dalším spuštění se HD samo vypne a hra to oznámí. Vypnout jde vždy
  i v Nastavení iPhonu, bez spouštění hry. Nic se nemusí kopírovat znovu.

<a id="hd-pamet"></a>
**⚠️ HD grafika a paměť (hlavně iPhony se 4 GB RAM, např. iPhone 12 a 13)**

Hra si paměť rozdělí jen jednou, při spuštění, a nechá si rezervu 600 MB. Kolik jí spotřebuje dlouhá hra na velké mapě,
**není vyzkoušené**. Nejdelší měření s HD trvalo asi 3 minuty na iPhonu 12: v menu zbývalo 931 MB, po 2 minutách hry
556 MB. Když paměť dojde, iOS hru **bez varování ukončí**. Telefonu ani datům to neuškodí, ale přijdeš o postup od
posledního uložení.

- Automatické ukládání (výchozí stav zapnuto, každou minutu) nech zapnuté a při delší hře ukládej i ručně.
- Když hra při hraní spadne, vypni „Vylepšená grafika (HD)" v Nastavení iPhonu. Samotné „Vyhlazené písmo" zabere málo.
- Samo se HD vypne, jen když hra spadne do minuty po spuštění, ne při pozdějším pádu.
- Pro dlouhé hry, velké mapy a multiplayer na iPhonu se 4 GB RAM doporučujeme hrát bez HD.
- Bez HD hra v menu zabere asi 750 MB z přibližně 2,1 GB, které iPhone 12 aplikaci dovolí.

## 10. Instalace bez Macu (soubor .ipa)

Soubor `KaM-Remake-r<verze>-ios-unsigned.ipa` je na GitHubu v **Releases**. Není podepsaný, iOS ho sám nenainstaluje.
Podepíše ho pomocný program tvým Apple ID, např. [Sideloadly](https://sideloadly.io/) (Windows i macOS). Je to program
třetí strany a chce přihlášení k Apple ID, zvaž proto použití zvláštního účtu.

1. Nainstaluj program, připoj iPhone / iPad kabelem a potvrď důvěru počítači.
2. Otevři v něm soubor `.ipa`, zadej Apple ID a spusť instalaci.
3. Na zařízení: Nastavení → Soukromí a zabezpečení → **Režim pro vývojáře**, potom Nastavení → Obecné →
   Správa VPN a zařízení → tvoje Apple ID → Důvěřovat.
4. Hru jednou spusť. Oznámí, že chybí data, a vytvoří si složku.
5. Do té složky nakopíruj ze své hry (r16397) složky `data, Campaigns, Maps, MapsMP, Music, Sounds, Tutorials` –
   přímo je, ne složku, ve které jsou. Aplikace Soubory → Na mém iPhonu / iPadu → KaM Remake (např. z flashky nebo
   cloudu), na Windows Apple Devices nebo iTunes → zařízení → Sdílení souborů → KaM Remake.
6. Hru úplně zavři a spusť znovu.

Po 7 dnech nainstaluj stejnou `.ipa` stejným programem a stejným Apple ID **přes stávající aplikaci**. Hru nemaž, přišel
bys o uložené hry i data. HD grafika se bez Macu vytvořit nedá.

Sestavení `.ipa` na Macu: `ios/scripts/build-ipa.sh` → `ios/build/ipa/`. **Nikdy nezveřejňuj podepsanou aplikaci**
z `ios/build/app/device`: obsahuje jméno, Team ID a identifikátory zařízení.

## 11. Co zatím nefunguje

- úvodní videa (přeskakují se),
- automatické hledání her v místní síti (potřebuje placený vývojářský účet, adresa se zadává ručně),
- vytváření HD grafiky přímo v iPhonu (jen kopie z Macu).
