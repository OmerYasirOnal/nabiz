import AppKit
import ServiceManagement

/// Arayüz dili: uygulamanın macOS tarafından seçilen yerelleştirmesi (tr veya en). NABIZ_LANG ile zorlanabilir (mağaza görselleri).
let appIsTurkish:Bool = {
    if let forced=ProcessInfo.processInfo.environment["NABIZ_LANG"] {return forced.hasPrefix("tr")}
    if let first=Bundle.main.preferredLocalizations.first,["tr","en"].contains(first),Bundle.main.localizations.contains("en") {return first=="tr"}
    return (Locale.preferredLanguages.first ?? "en").hasPrefix("tr")
}()
let appLocale=Locale(identifier:appIsTurkish ? "tr_TR":"en_US")
/// Türkçe ve İngilizce metin yan yana; uygulamanın diline göre biri döner.
func L(_ tr:String,_ en:String)->String {appIsTurkish ? tr:en}
func upper(_ text:String)->String {text.uppercased(with:appLocale)}

/// Sistem öğesinde yan yana gösterilebilenler. Ham değerler kalıcı ayar anahtarıdır; değiştirilmez.
enum MenuItem:String,CaseIterable {
    case status,cpu,memory,gpu
    var title:String {
        switch self {
        case .status: return L("Durum simgesi","Status icon")
        case .cpu: return Metric.cpu.title
        case .memory: return Metric.memory.title
        case .gpu: return Metric.gpu.title
        }
    }
}

/// Tüm kullanıcı tercihleri tek yerde. Anahtarlar 1.5 ve 1.6 ile uyumludur; yeni anahtarlar yokken eski görünüm korunur.
/// Yeni kurulumun daha sade varsayılanları `prepare` ile bir kez yazılır; mevcut kullanıcının hiçbir ayarına dokunulmaz.
enum Prefs {
    static var store=UserDefaults.standard
    private static func int(_ key:String,_ fallback:Int,_ allowed:[Int])->Int {
        guard store.object(forKey:key) != nil else {return fallback}
        let value=store.integer(forKey:key);return allowed.contains(value) ? value:fallback
    }
    private static func bool(_ key:String,_ fallback:Bool)->Bool { store.object(forKey:key)==nil ? fallback:store.bool(forKey:key) }

    private static let knownKeys=["menuMode","networkMode","networkDirection","refreshInterval","highlight","cpuThreshold","showPanelOnLaunch","historyEnabled","liveApps","historyRange"]
    /// İlk açılışta bir kez çalışır. Yeni kurulumsa sade varsayılanları yazar ve karşılamayı ister.
    static func prepare(existingData:Bool) {
        guard store.object(forKey:"setupVersion")==nil else {return}
        store.set(1,forKey:"setupVersion")
        guard !existingData,!knownKeys.contains(where:{store.object(forKey:$0) != nil}) else {return}
        menuItems=[.status,.cpu];networkMode=0;showPanelOnLaunch=false;panelDetails=false
        welcomePending=true
    }
    static var welcomePending:Bool { get{bool("welcomePending",false)} set{store.set(newValue,forKey:"welcomePending")} }

    /// 1.6 anahtarı: 0 CPU, 1 RAM, 2 kısa N. `menuItems` yoksa buradan türetilir; eski sürüme dönülürse de anlamlı kalır.
    static var menuMode:Int { get{int("menuMode",0,[0,1,2])} set{store.set(newValue,forKey:"menuMode")} }
    static var menuItems:[MenuItem] {
        get {
            guard let raw=store.array(forKey:"menuItems") as? [String] else {return [[.cpu],[.memory],[.status]][menuMode]}
            let known=MenuItem.allCases.filter{raw.contains($0.rawValue)}
            // Boş liste sistem öğesi gizli demektir; ama iki öğe birden gizlenip Nabız ulaşılmaz kalamaz.
            return known.isEmpty && networkMode==0 ? [.status]:known
        }
        set {
            let items=MenuItem.allCases.filter(newValue.contains)
            store.set(items.map(\.rawValue),forKey:"menuItems")
            if !items.isEmpty {menuMode=items.contains(.cpu) ? 0:items.contains(.memory) ? 1:2}
        }
    }
    /// Sistem öğesini gizler ya da son seçime en yakın hâliyle geri getirir.
    static var systemItemVisible:Bool {
        get{!menuItems.isEmpty}
        set{if newValue != systemItemVisible {menuItems=newValue ? [[.cpu],[.memory],[.status]][menuMode]:[]}}
    }
    /// 0 kapalı, 1 anlık hız, 2 bugünkü toplam.
    static var networkMode:Int { get{int("networkMode",1,[0,1,2])} set{store.set(newValue,forKey:"networkMode")} }
    /// 0 baskın yön, 1 yalnız indirme, 2 yalnız gönderme, 3 ikisi birlikte.
    static var networkDirection:Int { get{int("networkDirection",3,[0,1,2,3])} set{store.set(newValue,forKey:"networkDirection")} }
    static let intervals=[1,2,3,5]
    static var interval:Int { get{int("refreshInterval",3,intervals)} set{store.set(newValue,forKey:"refreshInterval")} }
    static var highlight:Bool { get{bool("highlight",true)} set{store.set(newValue,forKey:"highlight")} }
    static let thresholds=[70,80,90]
    static var cpuThreshold:Int { get{int("cpuThreshold",90,thresholds)} set{store.set(newValue,forKey:"cpuThreshold")} }
    /// Panelin "yoğun" dediği yük: uyarı kapalıyken de en yüksek eşik geçerlidir.
    static var loadThreshold:Int { highlight ? cpuThreshold:90 }
    static var showPanelOnLaunch:Bool { get{bool("showPanelOnLaunch",true)} set{store.set(newValue,forKey:"showPanelOnLaunch")} }
    static var historyEnabled:Bool { get{store.bool(forKey:"historyEnabled")} set{store.set(newValue,forKey:"historyEnabled")} }
    static var liveApps:Bool { get{bool("liveApps",true)} set{store.set(newValue,forKey:"liveApps")} }
    /// Panelde gizlenen ölçüler saklanır; ileride eklenen ölçü kendiliğinden görünür.
    static var panelMetrics:Set<Metric> {
        get{Set(Metric.allCases).subtracting(((store.array(forKey:"panelHidden") as? [String]) ?? []).compactMap(Metric.init(rawValue:)))}
        set{store.set(Metric.allCases.filter{!newValue.contains($0)}.map(\.rawValue),forKey:"panelHidden")}
    }
    /// Teknik bölüm. 1.6 kullanıcısı bu değerleri zaten görüyordu; onlarda açık başlar.
    static var panelDetails:Bool { get{bool("panelDetails",true)} set{store.set(newValue,forKey:"panelDetails")} }
    /// 0 sistemle aynı, 1 açık, 2 koyu.
    static var appearance:Int { get{int("appearance",0,[0,1,2])} set{store.set(newValue,forKey:"appearance")} }
    static func applyAppearance() {
        let wanted=[nil,NSAppearance(named:.aqua),NSAppearance(named:.darkAqua)][appearance]
        if NSApp.appearance?.name != wanted?.name {NSApp.appearance=wanted}
    }
}

/// Girişte açılma: macOS 13+ SMAppService. Kullanıcı açıkça seçmedikçe kaydedilmez.
enum LoginItem {
    static var enabled:Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval:Bool { SMAppService.mainApp.status == .requiresApproval }
    static func set(_ on:Bool) throws { if on {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()} }
}

/// Ayarlar: üç kısa bölüm. Her satır tek iş yapar; değişiklik anında uygulanır.
final class SettingsController:NSWindowController,NSWindowDelegate {
    private let look=Look.current
    private let width:CGFloat=440
    private var cardInset:CGFloat {look == .strip ? 0:14}
    /// `.strip` yönünde sağa yaslı etiket sütunu.
    private let labelColumn:CGFloat=142
    var onChange:(()->Void)?
    var onHistoryChange:((Bool)->Void)?
    var onOpenHistory:(()->Void)?
    var onClose:(()->Void)?

    private lazy var menuChips:[(MenuItem?,ChipButton)]=(MenuItem.allCases.map{($0,$0.title)}+[(nil,L("Ağ","Network"))]).map{($0.0,ChipButton($0.1,target:self,action:#selector(menuChipChanged(_:))))}
    private lazy var panelChips:[(Metric?,ChipButton)]=(Metric.allCases.map{($0,$0.title)}+[(nil,L("Uygulamalar","Apps"))]).map{($0.0,ChipButton($0.1,target:self,action:#selector(changed)))}
    private lazy var networkMode=popup([L("Anlık hız","Current speed"),L("Bugünkü kullanım","Used today")])
    private lazy var direction=popup([L("Hangisi fazlaysa","Whichever is higher"),L("Yalnız indirme","Download only"),L("Yalnız gönderme","Upload only"),L("İndirme ve gönderme","Download and upload")])
    private lazy var alert=popup([L("Uyarma","Never")]+Prefs.thresholds.map{L("%\($0) üstünde","Above \($0)%")})
    private lazy var interval=popup(Prefs.intervals.map{L("\($0) saniyede bir",$0==1 ? "Every second":"Every \($0) seconds")})
    private let appearance=PulseSegments(labels:[L("Otomatik","Automatic"),L("Açık","Light"),L("Koyu","Dark")])
    private let login=PulseSwitch(),showOnLaunch=PulseSwitch(),history=PulseSwitch()
    private let loginNote=label("",Look.current.font(11.5),Vital.heat,wraps:true)
    private var networkRow:NSView!,directionRow:NSView!
    private let root=vstack([],spacing:18)
    private let previewSystem=MenuMeter(),previewNetwork=MenuMeter()

    init() {
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:width+48,height:480),styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title=L("Nabız Ayarları","Nabız Settings");window.titlebarAppearsTransparent=true
        window.titleVisibility=look == .color ? .hidden:.visible;window.isReleasedWhenClosed=false
        let background=FillView(Vital.background);window.contentView=background
        super.init(window:window);window.delegate=self
        root.translatesAutoresizingMaskIntoConstraints=false;background.addSubview(root)
        var top=root.topAnchor.constraint(equalTo:background.topAnchor,constant:44)
        if look == .color {
            let field=previewField();background.addSubview(field)
            NSLayoutConstraint.activate([field.leadingAnchor.constraint(equalTo:background.leadingAnchor),field.trailingAnchor.constraint(equalTo:background.trailingAnchor),field.topAnchor.constraint(equalTo:background.topAnchor)])
            top=root.topAnchor.constraint(equalTo:field.bottomAnchor,constant:18)
        }
        NSLayoutConstraint.activate([top,root.leadingAnchor.constraint(equalTo:background.leadingAnchor,constant:24),root.widthAnchor.constraint(equalToConstant:width)])

        for control in [login,showOnLaunch,history] {control.target=self}
        appearance.target=self;appearance.action=#selector(changed);showOnLaunch.action=#selector(changed)
        login.action=#selector(toggleLogin);history.action=#selector(toggleHistory)

        networkRow=row(L("Ağ öğesi","Network item"),networkMode);directionRow=row(L("Ağ yönü","Network direction"),direction)
        section(L("Menü çubuğu","Menu bar"),[
            chipRow(L("Menü çubuğunda göster","Show in the menu bar"),menuChips.map{$0.1}),
            networkRow,directionRow,
            row(L("İşlemci uyarısı","Processor alert"),alert,L("Yük sürerse menü çubuğunda turuncu görünür.","Turns orange in the menu bar when the load persists.")),
        ])
        section(L("Panel","Panel"),[
            chipRow(L("Panelde göster","Show in the panel"),panelChips.map{$0.1}),
            row(L("Görünüm","Appearance"),appearance),
        ])
        loginNote.stringValue=L("macOS onayı gerekiyor: Sistem Ayarları › Genel › Giriş Öğeleri.","macOS approval needed: System Settings › General › Login Items.")
        let open=PillButton(title:L("Geçmişi aç","Open History"),tip:L("Geçmiş penceresini aç","Open the History window"),target:self,action:#selector(openHistory))
        section(L("Genel","General"),[
            row(L("Mac açılınca başlat","Start with your Mac"),login),loginNote,
            row(L("Başlayınca paneli aç","Open panel on start"),showOnLaunch),
            row(L("Yenileme","Refresh"),interval),
            row(L("Geçmişi kaydet","Record history"),history,L("Dakikada bir özet, 14 gün saklanır.","One summary per minute, kept for 14 days."),trailing:open),
        ])
        let version=(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String).map{" "+$0} ?? ""
        root.addArrangedSubview(label("Nabız\(version). "+L("Verileriniz bu Mac'ten çıkmaz.","Your data never leaves this Mac."),look.font(11.5),Vital.faint))
        load()
    }
    required init?(coder:NSCoder){fatalError()}

    private func popup(_ titles:[String])->NSPopUpButton {
        let button=NSPopUpButton();button.addItems(withTitles:titles);button.font=look.font(12.5);button.target=self;button.action=#selector(changed)
        button.setContentCompressionResistancePriority(.required,for:.horizontal);return button
    }
    /// `.color`: seçimlerin menü çubuğundaki hâli pencerenin tepesinde.
    private func previewField()->NSView {
        let field=FillView(look.palette.calmField.color);field.translatesAutoresizingMaskIntoConstraints=false
        let bar=FillView(NSColor(white:0,alpha:0.28),radius:13).size(height:38);bar.appearance=NSAppearance(named:.darkAqua)
        previewNetwork.section = .network
        let clock=label("9:41",.systemFont(ofSize:13,weight:.medium),.white)
        bar.embed(hstack([previewSystem.size(height:22),previewNetwork.size(height:22),symbolView("wifi",13,.white),clock],spacing:12),14,8)
        let title=label(L("Nabız size uysun","Make Nabız yours"),look.font(22,.bold),.white)
        let stack=vstack([title,bar],spacing:12);field.addSubview(stack);stack.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo:field.leadingAnchor,constant:24),stack.topAnchor.constraint(equalTo:field.topAnchor,constant:42),stack.bottomAnchor.constraint(equalTo:field.bottomAnchor,constant:-20)])
        bar.setAccessibilityElement(false);return field
    }
    private func section(_ title:String,_ rows:[NSView]) {
        let inner=width-cardInset*2
        for view in rows where !(view is NSButton) {view.widthAnchor.constraint(equalToConstant:inner).isActive=true}
        let outer:NSView
        if look == .strip {
            let heading=label(title,look.font(14,.semibold)),body=vstack(rows,spacing:12)
            outer=vstack((root.arrangedSubviews.isEmpty ? []:[hairline(width:width)])+[heading,body],spacing:12)
        } else {
            let card=Surface();card.embed(vstack(rows,spacing:look == .plain ? 11:13),cardInset,13)
            outer=vstack([label(title,look.font(13,.semibold)),card.size(width:width)],spacing:7)
        }
        root.addArrangedSubview(outer);outer.widthAnchor.constraint(equalToConstant:width).isActive=true
    }
    private func row(_ title:String,_ control:NSView,_ note:String?=nil,trailing:NSView?=nil)->NSView {
        control.setAccessibilityLabel(title);if let note {control.setAccessibilityHelp(note)}
        let name=label(title,look.font(13),look == .strip ? Vital.dim:Vital.text),inner=width-cardInset*2
        if look == .strip {
            name.alignment = .right;let controls=hstack([control]+(trailing.map{[$0]} ?? []),spacing:12)
            let right=note.map{vstack([controls,hint($0,inner-labelColumn-14)],spacing:4)} ?? controls
            return hstack([name.size(width:labelColumn,height:note==nil ? nil:22),right,spacer()],spacing:14,align:note==nil ? .centerY:.top)
        }
        let line=hstack([name,spacer()]+(trailing.map{[$0]} ?? [])+[control],spacing:10)
        guard let note else {return line}
        line.widthAnchor.constraint(equalToConstant:inner).isActive=true
        return vstack([line,hint(note,inner-60)],spacing:2)
    }
    private func hint(_ text:String,_ width:CGFloat)->NSTextField {
        let field=label(text,look.font(11.5),Vital.faint,wraps:true);field.preferredMaxLayoutWidth=width;return field.size(width:width)
    }
    /// Düğmeleri genişliğe sığdığı kadar yan yana, gerisini alt satıra dizer.
    private func chipRow(_ title:String,_ chips:[ChipButton])->NSView {
        let available=width-cardInset*2-(look == .strip ? labelColumn+28:0)
        var lines:[[NSView]]=[[]],used:CGFloat=0
        for chip in chips {
            let need=chip.intrinsicContentSize.width
            if used+need>available,!lines[lines.count-1].isEmpty {lines.append([]);used=0}
            lines[lines.count-1].append(chip);used+=need+6
        }
        let grid=vstack(lines.map{hstack($0,spacing:6)},spacing:6)
        grid.setAccessibilityElement(true);grid.setAccessibilityRole(.group);grid.setAccessibilityLabel(title)
        if look == .strip {
            let name=label(L("Göster","Show"),look.font(13),Vital.dim);name.alignment = .right
            return hstack([name.size(width:labelColumn,height:20),grid,spacer()],spacing:14,align:.top)
        }
        return vstack([label(title,look.font(13)),grid],spacing:8)
    }

    func load() {
        let items=Prefs.menuItems,metrics=Prefs.panelMetrics
        for (item,chip) in menuChips {chip.state=(item.map(items.contains) ?? (Prefs.networkMode != 0)) ? .on:.off}
        for (metric,chip) in panelChips {chip.state=(metric.map(metrics.contains) ?? Prefs.liveApps) ? .on:.off}
        if Prefs.networkMode>0 {networkMode.selectItem(at:Prefs.networkMode-1)}
        direction.selectItem(at:Prefs.networkDirection)
        networkRow.isHidden=Prefs.networkMode==0;directionRow.isHidden=Prefs.networkMode==0
        alert.selectItem(at:Prefs.highlight ? 1+(Prefs.thresholds.firstIndex(of:Prefs.cpuThreshold) ?? 2):0)
        interval.selectItem(at:Prefs.intervals.firstIndex(of:Prefs.interval) ?? 2)
        appearance.selectedSegment=Prefs.appearance
        showOnLaunch.state=Prefs.showPanelOnLaunch ? .on:.off
        history.state=Prefs.historyEnabled ? .on:.off
        login.state=LoginItem.enabled || LoginItem.needsApproval ? .on:.off
        loginNote.isHidden = !LoginItem.needsApproval
        if look == .color {
            previewSystem.items=items.map{MenuMeter.Item(kind:$0,value:$0 == .status ? nil:$0 == .cpu ? 24:$0 == .memory ? 61:12)}
            previewNetwork.traffic=localNumber(pairTraffic(4_600_000,96_000));previewNetwork.isHidden=Prefs.networkMode==0
            previewSystem.invalidateIntrinsicContentSize();previewNetwork.invalidateIntrinsicContentSize()
        }
        resizeToFit()
    }
    private func resizeToFit() {
        guard let window,let content=window.contentView else {return}
        content.layoutSubtreeIfNeeded()
        let top=content.isFlipped ? root.frame.minY:content.bounds.height-root.frame.maxY
        let size=NSSize(width:width+48,height:ceil(root.fittingSize.height+max(44,top)+18))
        var frame=window.frameRect(forContentRect:NSRect(origin:.zero,size:size))
        frame.origin=NSPoint(x:window.frame.minX,y:window.frame.maxY-frame.height)
        if abs(frame.height-window.frame.height)>0.5 {window.setFrame(frame,display:true)}
    }
    /// Sistem düğmelerinin hepsi kapanırsa sistem öğesi gizlenir; ağ da kapalıysa durum simgesi geri gelir.
    @objc private func menuChipChanged(_ sender:ChipButton) {
        Prefs.menuItems=menuChips.compactMap{item,chip in chip.state == .on ? item:nil}
        let network=menuChips.contains{$0.0==nil && $0.1.state == .on}
        if network != (Prefs.networkMode != 0) {Prefs.networkMode=network ? 1:0}
        load();onChange?()
    }
    @objc private func changed() {
        Prefs.panelMetrics=Set(panelChips.compactMap{metric,chip in chip.state == .on ? metric:nil})
        Prefs.liveApps=panelChips.contains{$0.0==nil && $0.1.state == .on}
        if Prefs.networkMode != 0 {Prefs.networkMode=networkMode.indexOfSelectedItem+1}
        Prefs.networkDirection=max(0,direction.indexOfSelectedItem)
        Prefs.highlight=alert.indexOfSelectedItem>0
        if alert.indexOfSelectedItem>0 {Prefs.cpuThreshold=Prefs.thresholds[alert.indexOfSelectedItem-1]}
        Prefs.interval=Prefs.intervals[max(0,interval.indexOfSelectedItem)]
        Prefs.appearance=appearance.selectedSegment;Prefs.applyAppearance()
        Prefs.showPanelOnLaunch=showOnLaunch.state == .on
        load();onChange?()
    }
    @objc private func toggleHistory(){Prefs.historyEnabled=history.state == .on;onHistoryChange?(Prefs.historyEnabled)}
    @objc private func openHistory(){onOpenHistory?()}
    @objc private func toggleLogin(){changeLogin(login.state == .on,window:window);load()}
    func windowDidBecomeKey(_ notification:Notification){load()}
    func windowWillClose(_ notification:Notification){onClose?()}
}
func changeLogin(_ on:Bool,window:NSWindow?) {
    do {try LoginItem.set(on)}
    catch {
        let alert=NSAlert();alert.messageText=L("Giriş öğesi değiştirilemedi","Couldn't change the login item");alert.informativeText=error.localizedDescription
        if let window {alert.beginSheetModal(for:window)}
    }
}
