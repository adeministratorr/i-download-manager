## Plan: Köprü anahtarı paketi, tam Edge desteği, dayanıklılık + 5 ufak düzeltme

### Commit 1 — bu oturumdaki mevcut düzeltmeler
Çalışan ağaçtaki 11 düzeltme (SegmentedDownloader, TorrentDownloader, VideoDownloader, LocalServer, ClipboardWatcher, background.js, UpdateChecker + xcstrings) derlenmiş halde ayrı bir commit'e alınır; yeni işler kendi commit'lerinde gelir.

### Faz A — Köprü anahtarı (3 parça)

**A1. Keychain'e taşıma** — Yeni `Services/BridgeTokenStore.swift` (kSecClassGenericPassword; service `tr.ademyuce.idownloadmanager`, account `bridge`; load/save/delete). `AppSettings.bridgeToken` bellek-içi önbellek olur; init'te UserDefaults'taki eski değer varsa Keychain'e yazılıp UserDefaults anahtarı silinir — **yeniden üretim yok** (uzantılar bozulmasın). `regenerateBridgeToken` Keychain'e yazar. `ServerController` değişmez; istek başına bloklayan SecItem okuması olmaz.

**A2. Sihirbaza token adımı** (`ExtensionSetupWizard.swift`) — Her üç akışta (Chromium, Firefox, Safari) son "bağlandı" adımından önce yeni adım: monospace token + "Kopyala" butonu + "uzantı popup'ı ▸ Settings ▸ Bridge token alanına yapıştır" yönlendirmesi (alan: `popup.html:50`). stepCount: Chromium 4→5, Firefox 2→3, Safari 3→4; nokta göstergeleri otomatik. Son adımdaki `connected`, token yapıştırılınca `extensionConnections` @Published push ile yeşile döner (zamanlayıcı gerekmez). Yeni dizgiler `Localizable.xcstrings`'e (en+tr) eklenir.
*(Not: native-host üzerinden otomatik token verme değerlendirildi; Keychain ACL istemleri kırılgan olduğu için bu fazda manuel yapıştırma + doğru hata tanısı seçildi.)*

**A3. Eklentide 403 tanısı** (`background.js`, `popup.js`, `popup.html`, `_locales/{en,tr}/messages.json`) — `ping()` 403'ü "kapalı"dan ayırır: `tokenRejected` işaretlenir; `ensureApp` boşuna uygulama açıp 12 sn yeniden denemez; `sendToApp` hatası token uyuşmazlığını söyler; popup "Köprü anahtarı uyuşmuyor — uygulamadan anahtarı yapıştırın" gösterip token alanına odaklanır. Böylece sihirbazda takılan kullanıcı kendi kendine teşhis edebilir.

### Faz B — Tam Edge desteği
- `BrowserIntegration.Kind`: `case edge` (opera ile firefox arasına), name "Microsoft Edge", bundleID `com.microsoft.edgemac`, extensionsPageURL `edge://extensions`, `isChromium`'a ekle. Ayarlar listesi, onboarding ve sihirbaz `.allCases` üzerinden otomatik alır.
- `NativeHostRegistry`: Edge manifest kökü zaten kayıtlı; `allowedChromiumIDs` `isChromium` ile otomatik tamamlanır — kod değişikliği yok.
- `background.js`: Edge algısı zaten var (`Edg/` UA) — değişiklik yok. `DownloadStore.browserBundleIDs` edge'i zaten biliyor (hand-off çalışır).
- Metinler: `SettingsView.swift:142` caption'a Edge; README.md/README.tr.md'ye tek satır; `icon` uygulaması kontrol edilir (NSWorkspace tabanlıysa otomatik, değilse ikon eklenir).

### Faz C — downloads.json dayanıklılığı
`DownloadStore.load()`: JSONSerialization ile diziye açılır, her girdi ayrı `JSONDecoder().decode(DownloadItem.self, ...)` ile çözülür; bozuk girdi atlanır (atlanan sayısı loglanır), sağlamlar listeye girer. isActive→paused normalizasyonu aynen kalır.

### Faz D — 5 ufak düzeltme
1. **Otomatik güncelleme istemi modal olmaktan çıkar:** `UpdateChecker.showUpdate` otomatik yolda `beginSheetModal` (mevcut pencereye); pencere yoksa `pendingRelease`'e konur, ilk pencere aktifleşince gösterilir. Manuel "Check for Updates" modal kalır (kullanıcı zaten bekliyor).
2. **Port alanı:** TextField String taslağa geçer; onChange'de yalnız geçerli değerler (1024–65535) settings'e yazılır, onSubmit/onDisappear'da taslak gerçek değerle eşitlenir. "5"→"5442" yazımı artık bozulmaz.
3. **⌘N yarışı:** `AppPresence`'e `pendingAddSheet` bayrağı; `App.swift:132-137`'deki 0.2 sn `asyncAfter` kaldırılır; `ContentView` onAppear + `.showMainWindow` onReceive'de bayrak tüketilir.
4. **"Original" konteyner:** `AppSettings.ytdlpFormatArguments` "original" seçiminde `--merge-output-format` eklemeyi bırakır (yt-dlp varsayılanı kullanılır).
5. **Torrent klasör-farkı çapraz üstlenmesi:** `DownloadStore`, aynı çıktı klasörünü paylaşan başka etkin torrent varken `TorrentDownloader.run`'a `diffReliable=false` geçirir; o durumda before/after farkı kullanılmaz, yalnız "Download complete:" yolları alınır.

### Faz E — Doğrulama ve sürüm
- Her fazda `xcodebuild` (Debug, CODE_SIGNING_ALLOWED=NO) + JS'lerde `node --check`.
- Sürüm 1.4.3: `project.yml` + `Extension/manifest.json` + `xcodegen generate` (pbxproj senkronu) — ayrı son commit. Firefox XPI yeniden imzası yayın akışında `build.sh`'in mevcut işi.
- Commit planı: (2) bridge token, (3) Edge, (4) downloads.json + ufak düzeltmeler, (5) sürüm 1.4.3.
- Manuel test listesi: sihirbazın Chromium/Firefox/Safari akışları token adımıyla baştan sona; yanlış token'da popup mesajı; Edge'de prepare + load unpacked + bağlantı; elle bozulmuş tek girdili downloads.json'da listenin korunması; port alanına kademeli yazım; "Original" indirmede merge çıktısının mkv'ye zorlanmaması.