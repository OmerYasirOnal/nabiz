import AppKit
import UniformTypeIdentifiers

// Paneller: önce "Mac'im iyi mi" cevabı, sonra seçili ölçüler, istenirse teknik ayrıntılar.

/// Panellerin ortak eylemleri. AppDelegate bağlar; paneller yalnız gösterir.
struct PanelActions {
    var history:()->Void={}
    var settings:()->Void={}
    var pause:()->Void={}
    var quit:()->Void={}
    /// Öteki paneli açar; menü çubuğunda tek öğe varken de iki panele ulaşılır.
    var open:(_ network:Bool)->Void={_ in}
}

/// Sabit kapasiteli, yalnız bellekte tutulan ölçüm izi.
struct Series {
    static let capacity=60
    private(set) var values:[Double]=[]
    mutating func add(_ value:Double?) {
        guard let value,value.isFinite else {return}
        values.append(value);if values.count>Self.capacity {values.removeFirst(values.count-Self.capacity)}
    }
    mutating func clear(){values=[]}
    var average:Double? {values.isEmpty ? nil:values.reduce(0,+)/Double(values.count)}
}

/// Panel kapalıyken de dolan son ölçümler (yalnız bellekte; diske yazılmaz).
struct Traces {
    var cpu=Series(),down=Series(),up=Series()
    private(set) var peakDown:Double?,peakUp:Double?
    mutating func add(_ s:Snapshot) {
        cpu.add(s.cpu)
        if let d=s.download,let u=s.upload,d.isFinite,u.isFinite {
            down.add(Swift.max(0,d));up.add(Swift.max(0,u))
            peakDown=Swift.max(peakDown ?? 0,d);peakUp=Swift.max(peakUp ?? 0,u)
        }
    }
    mutating func clear(){cpu.clear();down.clear();up.clear()}
}

// MARK: Panel başlığı

/// Durum cümlesi, nedeni ve varsa tek eylem.
final class StatusHeader: NSView {
    private let icon=NSImageView()
    private let title=label("",Style.font(16,.semibold),wraps:true)
    private let detail=label("",Style.font(12.5),Vital.dim,wraps:true)
    private var button:PillButton!
    private var action:HealthAction?
    init() {
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        button=PillButton(title:" ",tip:"",target:self,action:#selector(actionTapped))
        let textWidth=BasePanel.width-42
        for field in [title,detail] {field.preferredMaxLayoutWidth=textWidth;field.size(width:textWidth)}
        let texts=vstack([title,detail,button],spacing:3);texts.setCustomSpacing(10,after:detail)
        icon.setAccessibilityElement(false);icon.size(width:32,height:32);icon.imageScaling = .scaleNone
        let row=hstack([icon,texts],spacing:10,align:.top)
        row.translatesAutoresizingMaskIntoConstraints=false;addSubview(row)
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo:leadingAnchor,constant:Style.inset),row.topAnchor.constraint(equalTo:topAnchor,constant:16),row.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-2)])
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ verdict:Verdict,symbol:String?=nil,tint:NSColor?=nil) {
        title.stringValue=verdict.headline;detail.stringValue=verdict.detail
        icon.image=symbolImage(symbol ?? (verdict.severity == .calm ? "checkmark.circle.fill":verdict.severity == .busy ? "gauge.with.dots.needle.67percent":"exclamationmark.triangle.fill"),26,.regular)
        icon.contentTintColor=tint ?? Vital.status(verdict.severity)
        action=verdict.action;button.show(action != nil)
        if let action {button.setTitle(action == .storage ? L("Depolama ayarlarını aç","Open Storage settings"):L("Etkinlik Monitörü'nü aç","Open Activity Monitor"));button.toolTip=nil}
    }
    @objc private func actionTapped(){if let action {runHealthAction(action)}}
}
func runHealthAction(_ action:HealthAction) {
    switch action {
    case .activityMonitor: if let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.ActivityMonitor") {NSWorkspace.shared.open(url)}
    case .storage: if let url=URL(string:"x-apple.systempreferences:com.apple.settings.Storage") {NSWorkspace.shared.open(url)}
    }
}

// MARK: Ölçü satırı

final class MetricView: NSView {
    let metric:Metric
    private let value=label(noValue,Style.digits(14,.semibold)),word=label("",Style.font(11.5),Vital.dim)
    private let bar=LevelBar()
    init(_ metric:Metric) {
        self.metric=metric
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        let title=label(metric.title,Style.font(13,.medium))
        for text in [title,value] {text.setContentCompressionResistancePriority(.required,for:.horizontal)}
        toolTip=metric.explanation;value.alignment = .right
        embed(hstack([symbolView(metric.symbol,15),vstack([title,word],spacing:1),spacer(),bar.size(width:64,height:5),value.size(width:70)],spacing:10),12,0)
        size(width:BasePanel.width,height:47)
        setAccessibilityElement(true);setAccessibilityRole(.staticText);setAccessibilityLabel(metric.title);setAccessibilityHelp(metric.explanation);setAccessibilityChildren([])
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ r:Reading) {
        let tint=Vital.status(r.severity)
        value.stringValue=r.value;value.textColor=r.severity == .calm ? Vital.text:tint
        word.stringValue=r.word
        bar.fraction=r.fraction;bar.tint=tint;bar.isHidden=r.fraction==nil
        setAccessibilityValue("\(r.value), \(r.word)")
    }
}

/// Uygulama satırları: simge, ad, bütün Mac'e oranı.
final class AppsView: NSView {
    private struct Row {let view:NSView,icon:NSImageView,name:NSTextField,bar:LevelBar,value:NSTextField}
    private var rows:[Row]=[]
    private let message=label("",Style.font(12.5),Vital.dim)
    private var icons:[String:NSImage]=[:]
    /// Çalışan uygulamanın simgesi. Mağaza görselleri örnek adlar için değiştirir.
    static var iconSource:(String)->NSImage? = { name in
        let web=name==Health.friendlyName("com.apple.WebKit")
        return NSWorkspace.shared.runningApplications.first{web ? $0.bundleIdentifier=="com.apple.Safari":$0.localizedName==name || $0.executableURL?.lastPathComponent==name}?.icon
    }
    init() {
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        let width=BasePanel.width-24
        let title=caption(L("En çok çalışan uygulamalar","Busiest apps"),color:Vital.dim)
        title.toolTip=L("Son birkaç saniyede bütün işlem gücünün ne kadarını kullandıkları. Yalnız sizin uygulamalarınız; kaydedilmez.","How much of your Mac's total computing power they used in the last few seconds. Your apps only; not saved.")
        rows=(0..<3).map{_ in
            let icon=NSImageView().size(width:18,height:18);icon.imageScaling = .scaleProportionallyUpOrDown;icon.setAccessibilityElement(false);icon.contentTintColor=Vital.faint
            let name=label("",Style.font(13)),value=label("",Style.digits(12.5,.medium),Vital.text);value.alignment = .right
            name.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
            let bar=LevelBar().size(width:64,height:5)
            let line=hstack([icon,name,spacer(),bar,value.size(width:42)]).size(width:width,height:24)
            line.setAccessibilityElement(true);line.setAccessibilityRole(.staticText);line.setAccessibilityChildren([])
            return Row(view:line,icon:icon,name:name,bar:bar,value:value)
        }
        // Satır sayısı değişince panel zıplamasın: yer hep üç satırlık, boşken ileti ortada.
        let box=NSView().size(width:width,height:76),list=vstack(rows.map{$0.view},spacing:2)
        for view in [list,message] as [NSView] {view.translatesAutoresizingMaskIntoConstraints=false;box.addSubview(view)}
        NSLayoutConstraint.activate([list.topAnchor.constraint(equalTo:box.topAnchor),list.leadingAnchor.constraint(equalTo:box.leadingAnchor),message.centerXAnchor.constraint(equalTo:box.centerXAnchor),message.centerYAnchor.constraint(equalTo:box.centerYAnchor)])
        let card=Surface();embed(card);embed(vstack([title,box],spacing:5),12,11);widthAnchor.constraint(equalToConstant:BasePanel.width).isActive=true
    }
    required init?(coder:NSCoder){fatalError()}
    private var waiting=true
    /// Duraklatılınca ilk ölçüm gelmeyecek; "Ölçülüyor" asılı kalmasın.
    var paused=false {didSet{if waiting {message.stringValue=waitingText}}}
    private var waitingText:String {paused ? L("Duraklatıldı","Paused"):L("Ölçülüyor…","Measuring…")}
    func set(_ apps:[AppLoad]?) {
        let shown=apps ?? [];waiting=apps==nil
        message.isHidden = !shown.isEmpty
        message.stringValue=waiting ? waitingText:L("Şu an belirgin bir yük yok.","Nothing is using much power right now.")
        for (index,row) in rows.enumerated() {
            guard index<shown.count else {row.view.isHidden=true;continue}
            let app=shown[index],share=Health.share(app.cpu);row.view.isHidden=false
            if row.name.stringValue != app.name {row.name.stringValue=app.name;row.icon.image=icon(app.name)}
            row.value.stringValue=share<1 ? "<"+pct(1):pct(share);row.bar.fraction=share/100
            row.view.setAccessibilityLabel("\(app.name), \(row.value.stringValue)")
        }
    }
    private func icon(_ name:String)->NSImage? {
        if let known=icons[name] {return known}
        let image=Self.iconSource(name) ?? NSWorkspace.shared.icon(for:.applicationBundle)
        if icons.count>24 {icons=[:]}
        icons[name]=image;return image
    }
}

/// Teknik terimler yalnız burada; her satırın ne demek olduğu altında yazar.
final class DetailRows: NSView {
    private var rows:[String:(NSView,NSTextField)]=[:]
    init(_ specs:[(String,String,String?)]) {
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        let width=BasePanel.width-24
        var views:[NSView]=[]
        for (key,title,hint) in specs {
            let value=label(noValue,Style.digits(12.5,.medium));value.alignment = .right;value.setContentCompressionResistancePriority(.required,for:.horizontal)
            let name=label(title,Style.font(12.5));name.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
            let line=hstack([name,spacer(),value]).size(width:width)
            let row:NSView
            if let hint {let note=label(hint,Style.font(11.5),Vital.faint,wraps:true);note.preferredMaxLayoutWidth=width;note.size(width:width);row=vstack([line,note],spacing:1)} else {row=line}
            row.setAccessibilityElement(true);row.setAccessibilityRole(.staticText);row.setAccessibilityLabel(title);row.setAccessibilityChildren([])
            if let hint {row.setAccessibilityHelp(hint)}
            rows[key]=(row,value);views.append(row)
        }
        let stack=vstack(views,spacing:9)
        let card=Surface();embed(card);embed(stack,12,11);widthAnchor.constraint(equalToConstant:BasePanel.width).isActive=true
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ key:String,_ text:String?) {
        guard let row=rows[key] else {return}
        row.0.show(text != nil)
        if let text {row.1.stringValue=text;row.0.setAccessibilityValue(text)}
    }
}

// MARK: Ortak iskelet

class BasePanel: NSViewController {
    static let width:CGFloat=336
    static var fullWidth:CGFloat {width+Style.inset*2}
    var actions=PanelActions()
    let content=vstack([],spacing:12)
    /// Yalnız kayıt hatası gibi önemli durumlarda görünür.
    private let problem=label("",Style.font(12),Vital.alert,wraps:true)
    private var pauseButton:PillButton?
    private var detailsButton:PillButton?
    private(set) var paused=false
    private var ready=false
    private var headerView:NSView?
    private static let headerGap:CGFloat=14,bottomInset:CGFloat=12

    func makeView(header:NSView) {
        view=FillView(Vital.background);headerView=header
        view.addSubview(header);view.addSubview(content);content.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([view.widthAnchor.constraint(equalToConstant:Self.fullWidth),
            header.topAnchor.constraint(equalTo:view.topAnchor),header.leadingAnchor.constraint(equalTo:view.leadingAnchor),header.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            content.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:Style.inset),content.topAnchor.constraint(equalTo:header.bottomAnchor,constant:Self.headerGap),
            content.bottomAnchor.constraint(equalTo:view.bottomAnchor,constant:-Self.bottomInset)])
    }
    var isNetwork:Bool {false}
    func addFooter() {
        problem.isHidden=true;problem.size(width:Self.width);content.addArrangedSubview(problem)
        let history=PillButton(title:L("Geçmiş","History"),tip:L("Geçmiş penceresini aç","Open the History window"),kind:.quiet,target:self,action:#selector(openHistory))
        let details=PillButton(title:L("Ayrıntılar","Details"),tip:L("Teknik değerleri göster ya da gizle","Show or hide technical values"),kind:.quiet,target:self,action:#selector(toggleDetails))
        let pause=PillButton(symbol:"pause.fill",tip:L("İzlemeyi duraklat","Pause monitoring"),kind:.quiet,target:self,action:#selector(togglePause))
        let settings=PillButton(symbol:"gearshape",tip:L("Ayarlar","Settings"),kind:.quiet,target:self,action:#selector(openSettings))
        let quit=PillButton(symbol:"power",tip:L("Nabız'dan çık","Quit Nabız"),kind:.quiet,target:self,action:#selector(quitApp))
        let other=PillButton(title:isNetwork ? L("Sistem","System"):L("Ağ","Network"),tip:isNetwork ? L("Sistem paneline geç","Switch to the system panel"):L("Ağ paneline geç","Switch to the network panel"),kind:.quiet,target:self,action:#selector(openOther))
        pauseButton=pause;detailsButton=details
        content.addArrangedSubview(hstack([other,history,details,spacer(),pause,settings,quit],spacing:2).size(width:Self.width))
        setPaused(paused);applyDetails(Prefs.panelDetails);ready=true
    }
    /// Alt sınıf teknik bölümünü açar ya da kapatır.
    func applyDetails(_ shown:Bool) {
        detailsButton?.setTitle(shown ? L("Daha az","Less"):L("Ayrıntılar","Details"))
        detailsButton?.setAccessibilityExpanded(shown)
    }
    func refreshHeader(){}
    func setPaused(_ paused:Bool) {
        self.paused=paused
        pauseButton?.setSymbol(paused ? "play.fill":"pause.fill",tip:paused ? L("İzlemeyi sürdür","Resume monitoring"):L("İzlemeyi duraklat","Pause monitoring"))
        if ready {refreshHeader();fitSize()}
    }
    static var pausedVerdict:Verdict {Verdict(severity:.calm,headline:L("İzleme duraklatıldı","Monitoring is paused"),detail:L("Değerler duraklatıldığı andaki hâliyle duruyor.","Values are frozen at the moment you paused."),action:nil)}
    func showStatus(_ sample:Snapshot){problem.stringValue=sample.storageError ?? "";problem.show(sample.storageError != nil)}
    /// Yükseklik parçalardan toplanır: NSViewController önceki preferredContentSize'ı kök görünüme kısıt olarak
    /// koyduğundan kökün fittingSize'ı küçülmez ve kapanan bölümün yeri boş kalırdı.
    func fitSize() {
        guard let headerView else {return}
        view.layoutSubtreeIfNeeded()
        let size=NSSize(width:Self.fullWidth,height:ceil(headerView.fittingSize.height+Self.headerGap+content.fittingSize.height+Self.bottomInset))
        if abs(size.height-preferredContentSize.height)>0.5 || preferredContentSize.width != size.width {preferredContentSize=size}
    }
    @objc private func toggleDetails(){Prefs.panelDetails.toggle();applyDetails(Prefs.panelDetails);fitSize()}
    @objc private func openOther(){actions.open(!isNetwork)}
    @objc private func openHistory(){actions.history()}
    @objc private func openSettings(){actions.settings()}
    @objc private func togglePause(){actions.pause()}
    @objc private func quitApp(){actions.quit()}
}

// MARK: Sistem paneli

final class SystemPanel: BasePanel {
    private let header=StatusHeader()
    private lazy var metrics:[Metric:MetricView]=Dictionary(uniqueKeysWithValues:Metric.allCases.map{($0,MetricView($0))})
    private let list=vstack([]),card=Surface()
    private var shown:[Metric]?
    private let apps=AppsView()
    private let details=DetailRows([
        ("split",L("İşlemci payı","Processor split"),nil),
        ("pressure",L("Bellek baskısı","Memory pressure"),L("macOS'un belleği yönetirken ne kadar zorlandığı.","How hard macOS is working to manage memory.")),
        ("ram",L("Kullanılan bellek","Memory used"),nil),
        ("compressed",L("Sıkıştırılmış bellek","Compressed memory"),L("Yer açmak için küçültülen veri; olağandır.","Data squeezed to make room; this is normal.")),
        ("swap",L("Diske taşınan bellek (swap)","Memory moved to disk (swap)"),L("Bellek yetmeyince diske yazılan veri. Sürekli artıyorsa çok fazla uygulama açıktır.","Written to disk when memory runs short. If it keeps growing, too many apps are open.")),
        ("fans",L("Fan hızı","Fan speed"),L("0 fanın durduğunu gösterir. Nabız fan ayarını değiştirmez.","0 means the fan is stopped. Nabız never changes fan settings.")),
        ("sensor",L("En sıcak işlemci çekirdeği","Hottest processor core"),nil),
    ])
    private var verdict:Verdict?

    override func loadView() {
        makeView(header:header)
        card.embed(list);content.addArrangedSubview(card)
        content.addArrangedSubview(apps);content.addArrangedSubview(details)
        addFooter();arrange();refreshHeader()
    }
    override func applyDetails(_ shown:Bool){super.applyDetails(shown);details.show(shown)}
    override func refreshHeader() {
        apps.paused=paused
        if paused {header.set(Self.pausedVerdict,symbol:"pause.circle.fill",tint:Vital.faint)}
        else {header.set(verdict ?? Verdict(severity:.calm,headline:L("Ölçüm bekleniyor","Waiting for a reading"),detail:L("İlk değerler birkaç saniye içinde gelir.","The first values arrive in a few seconds.")),symbol:verdict==nil ? "hourglass":nil)}
    }
    /// Seçili ölçüleri yerleştirir; yalnız seçim değişince yeniden kurulur.
    private func arrange() {
        let wanted=Metric.allCases.filter{Prefs.panelMetrics.contains($0)}
        guard wanted != shown else {return}
        shown=wanted
        list.arrangedSubviews.forEach{list.removeArrangedSubview($0);$0.removeFromSuperview()}
        for (i,metric) in wanted.enumerated() {
            if i>0 {list.addArrangedSubview(hstack([NSView().size(width:44,height:1),hairline(width:Self.width-44)],spacing:0))}
            list.addArrangedSubview(metrics[metric]!)
        }
        card.show(!wanted.isEmpty)
    }
    func update(_ sample:Snapshot,traces:Traces) {
        _ = view
        arrange()
        let thermal=thermalLevel(),interval=Prefs.interval,threshold=Prefs.loadThreshold
        let friendly=sample.liveApps.map(Health.friendly)
        verdict=Health.evaluate(sample,sustainedCPU:Health.sustained(traces.cpu.values,interval:interval),apps:Prefs.liveApps ? friendly ?? []:[],thermal:thermal,threshold:threshold)
        refreshHeader()
        for metric in shown ?? [] {metrics[metric]?.set(Health.reading(metric,sample,traces:traces,thermal:thermal,threshold:threshold,interval:interval))}
        apps.show(Prefs.liveApps)
        if Prefs.liveApps {apps.set(friendly)}
        details.set("split",sample.cpuUser.flatMap{user in sample.cpuSystem.map{L("uygulamalar \(pct(user)) · macOS \(pct($0))","apps \(pct(user)) · macOS \(pct($0))")}} ?? noValue)
        details.set("pressure",pressureText(sample.pressure))
        details.set("ram",sample.memoryValid ? localNumber(gib(sample.ramUsed))+" / "+memoryText(sample.ramTotal):noValue)
        details.set("compressed",memoryText(sample.compressed));details.set("swap",memoryText(sample.swap))
        details.set("fans",sample.fans.isEmpty ? nil:sample.fans.map{$0.0.map{String(format:"%.0f",$0)} ?? noValue}.joined(separator:" / ")+L(" devir/dk"," RPM"))
        details.set("sensor",sample.sensors ? sample.temperature.map{String(format:"%.0f °C",$0)} ?? noValue:nil)
        showStatus(sample);fitSize()
    }
}

// MARK: Ağ paneli

/// "Bugün ↓ 3,4 GB ↑ 212 MB" satırı.
private final class PeriodView: NSView {
    let title:NSTextField,down:NSTextField,up:NSTextField
    init(_ name:String,tip:String,width:CGFloat) {
        title=label(name,Style.font(13,.medium))
        down=label(noValue,Style.digits(12.5),Vital.down);up=label(noValue,Style.digits(12.5),Vital.up)
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false;toolTip=tip
        for field in [down,up] {field.alignment = .right;field.setContentCompressionResistancePriority(.required,for:.horizontal)}
        embed(hstack([title,spacer(),down.size(width:92),up.size(width:92)],spacing:4));size(width:width,height:36)
        setAccessibilityElement(true);setAccessibilityRole(.staticText);setAccessibilityLabel(name);setAccessibilityHelp(tip);setAccessibilityChildren([])
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ d:String,_ u:String) {
        down.stringValue="↓ "+d;up.stringValue="↑ "+u
        setAccessibilityValue(L("indirme \(d), gönderme \(u)","download \(d), upload \(u)"))
    }
}

final class NetworkPanel: BasePanel {
    override var isNetwork:Bool {true}
    private let header=StatusHeader()
    private let downValue=label(noValue,Style.digits(22,.semibold)),upValue=label(noValue,Style.digits(22,.semibold))
    private let trace=TraceView()
    private var periods:[String:PeriodView]=[:]
    private var detailBox:NSView!
    private var sentence:(String,String)?

    private func speedBlock(_ title:String,_ arrow:String,_ value:NSTextField,_ color:NSColor)->NSView {
        let name=label(title,Style.font(12.5,.medium),Vital.dim)
        let block=vstack([hstack([symbolView(arrow,12,color,box:16),name],spacing:4),value],spacing:2)
        block.setAccessibilityElement(true);block.setAccessibilityRole(.staticText);block.setAccessibilityLabel(title);block.setAccessibilityChildren([]);return block
    }
    override func loadView() {
        let downTitle=L("İndirme","Download"),upTitle=L("Gönderme","Upload")
        trace.setAccessibilityElement(false)
        let day=[("today",L("Bugün","Today"),L("Bugün Nabız açıkken geçen veri.","Data used today while Nabız was open.")),
                 ("week",L("Son 7 gün","Last 7 days"),L("Bugün dahil, yalnız Nabız'ın açık olduğu süreler.","Including today; only while Nabız was open.")),
                 ("month",L("Bu ay","This month"),L("Bu takvim ayında, yalnız Nabız açıkken.","This calendar month; only while Nabız was open."))]
        let extra=[("average",L("Ortalama hız","Average speed"),L("Grafiğin kapsadığı dakikaların ortalaması.","Average over the minutes in the graph.")),
                   ("peak",L("En yüksek hız","Highest speed"),L("Nabız açıldığından beri.","Since Nabız was opened.")),
                   ("total",L("Toplam","All time"),L("Kayıtlı bütün günler.","All recorded days."))]
        func rows(_ specs:[(String,String,String)],width:CGFloat)->[NSView] {
            specs.map{key,name,tip in let v=PeriodView(name,tip:tip,width:width);periods[key]=v;return v}
        }
        makeView(header:header)
        let speeds=hstack([speedBlock(downTitle,"arrow.down",downValue,Vital.down),speedBlock(upTitle,"arrow.up",upValue,Vital.up)],spacing:0,align:.top)
        speeds.distribution = .fillEqually;speeds.size(width:Self.width-24)
        let hero=Surface();hero.embed(vstack([speeds,trace.size(width:Self.width-24,height:84)],spacing:10),12,12);content.addArrangedSubview(hero)
        content.addArrangedSubview(card(rows(day,width:Self.width-24)));detailBox=card(rows(extra,width:Self.width-24))
        content.addArrangedSubview(detailBox)
        let note=label(L("Wi‑Fi ve Ethernet birlikte; yalnız Nabız açıkken ölçülür.","Wi‑Fi and Ethernet together; measured only while Nabız is open."),Style.font(11.5),Vital.faint,wraps:true)
        note.preferredMaxLayoutWidth=Self.width;content.addArrangedSubview(note.size(width:Self.width))
        addFooter();refreshHeader()
    }
    private func card(_ rows:[NSView])->NSView {
        var views:[NSView]=[]
        for (i,row) in rows.enumerated() {if i>0 {views.append(hairline(width:Self.width-24))};views.append(row)}
        let surface=Surface();surface.embed(vstack(views),12,2);return surface
    }
    override func applyDetails(_ shown:Bool){super.applyDetails(shown);detailBox.show(shown)}
    override func refreshHeader() {
        let text=sentence ?? Health.network(down:nil,up:nil)
        if paused {header.set(Self.pausedVerdict,symbol:"pause.circle.fill",tint:Vital.faint)}
        else {header.set(Verdict(severity:.calm,headline:text.0,detail:text.1,action:nil),symbol:"network",tint:Vital.down)}
    }
    func update(_ sample:Snapshot,traces:Traces) {
        _ = view
        sentence=Health.network(down:sample.download,up:sample.upload);refreshHeader()
        downValue.stringValue=speed(sample.download);upValue.stringValue=speed(sample.upload)
        for value in [downValue,upValue] {(value.superview as? NSStackView)?.setAccessibilityValue(value.stringValue);value.superview?.superview?.setAccessibilityValue(value.stringValue)}
        trace.down=traces.down.values;trace.up=traces.up.values
        periods["average"]?.set(speed(traces.down.average),speed(traces.up.average))
        periods["peak"]?.set(speed(traces.peakDown),speed(traces.peakUp))
        for (key,total) in [("today",sample.today),("week",sample.week),("month",sample.month),("total",sample.total)] {periods[key]?.set(bytes(total.received),bytes(total.sent))}
        let parser=DateFormatter();parser.locale=Locale(identifier:"en_US_POSIX");parser.dateFormat="yyyy-MM-dd"
        if let first=sample.since.flatMap({parser.date(from:$0)}) {
            let shown=DateFormatter();shown.locale=appLocale;shown.setLocalizedDateFormatFromTemplate("dMMM")
            periods["total"]?.title.stringValue=L("Toplam","All time")+" · "+shown.string(from:first)
        }
        showStatus(sample);fitSize()
    }
}
