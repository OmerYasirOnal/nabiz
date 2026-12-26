import AppKit
import UniformTypeIdentifiers

// Paneller: önce "Mac'im iyi mi" cevabı, sonra seçili ölçüler, istenirse teknik ayrıntılar.
// Bilgi üç görsel yönde de aynıdır (Theme.swift, Look); yalnız yerleşim değişir.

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
    var max:Double? {values.max()}
    var average:Double? {values.isEmpty ? nil:values.reduce(0,+)/Double(values.count)}
}

/// Panel kapalıyken de dolan son ölçümler (yalnız bellekte; diske yazılmaz).
struct Traces {
    var cpu=Series(),memory=Series(),gpu=Series(),heat=Series(),down=Series(),up=Series()
    private(set) var peakDown:Double?,peakUp:Double?
    mutating func add(_ s:Snapshot) {
        cpu.add(s.cpu);gpu.add(s.gpu)
        memory.add(s.memoryValid && s.ramTotal>0 ? s.ramUsed/s.ramTotal*100:nil)
        heat.add(s.sensors ? s.temperature:Double(thermalLevel()+1)*25)
        if let d=s.download,let u=s.upload,d.isFinite,u.isFinite {
            down.add(Swift.max(0,d));up.add(Swift.max(0,u))
            peakDown=Swift.max(peakDown ?? 0,d);peakUp=Swift.max(peakUp ?? 0,u)
        }
    }
    mutating func clear(){cpu.clear();memory.clear();gpu.clear();heat.clear();down.clear();up.clear()}
}

// MARK: Panel başlığı

/// Durum cümlesi, nedeni ve varsa tek eylem. `.color` yönünde renk alanıdır.
final class StatusHeader: FillView {
    private let look=Look.current
    private let icon=NSImageView()
    private let title:NSTextField
    private let detail:NSTextField
    private var button:PillButton!
    private var action:HealthAction?
    private let onField=Look.current == .color
    /// Renk alanının altındaki isteğe bağlı içerik (iz, hızlar).
    init(extra:NSView?=nil,extraBleeds:Bool=false) {
        let ink:NSColor=Look.current == .color ? .white:Vital.text
        title=label("",look.font(look == .color ? 23:look == .plain ? 16:15,look == .color ? .bold:.semibold),ink,wraps:true)
        detail=label("",look.font(look == .color ? 13:12.5),onField ? .white:Vital.dim,wraps:true)
        super.init(.clear)
        translatesAutoresizingMaskIntoConstraints=false
        button=PillButton(title:" ",tip:"",kind:onField ? .onField:.normal,target:self,action:#selector(actionTapped))
        let inset=look.inset,width=BasePanel.width
        let textWidth=look == .plain ? width-42:look == .strip ? width-18:width
        for field in [title,detail] {field.preferredMaxLayoutWidth=textWidth;field.size(width:textWidth)}
        let texts=vstack([title,detail,button],spacing:look == .color ? 4:3);texts.setCustomSpacing(10,after:detail)
        icon.setAccessibilityElement(false);icon.size(width:look == .plain ? 32:10,height:look == .plain ? 32:20)
        icon.imageScaling = .scaleNone
        let row=look == .color ? hstack([texts]):hstack([icon,texts],spacing:look == .plain ? 10:8,align:.top)
        row.translatesAutoresizingMaskIntoConstraints=false;addSubview(row)
        var constraints=[row.leadingAnchor.constraint(equalTo:leadingAnchor,constant:inset),row.topAnchor.constraint(equalTo:topAnchor,constant:look == .color ? 20:16)]
        if let extra {
            extra.translatesAutoresizingMaskIntoConstraints=false;addSubview(extra)
            let x=extraBleeds ? 0:inset
            constraints+=[extra.topAnchor.constraint(equalTo:row.bottomAnchor,constant:14),extra.leadingAnchor.constraint(equalTo:leadingAnchor,constant:x),extra.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-x),extra.bottomAnchor.constraint(equalTo:bottomAnchor,constant:extraBleeds ? 0:-18)]
        } else {constraints.append(row.bottomAnchor.constraint(equalTo:bottomAnchor,constant:look == .color ? -20:-2))}
        NSLayoutConstraint.activate(constraints)
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ verdict:Verdict,symbol:String?=nil,tint:NSColor?=nil,field:NSColor?=nil) {
        title.stringValue=verdict.headline;detail.stringValue=verdict.detail
        let color=tint ?? look.palette.status(verdict.severity)
        switch look {
        case .plain:
            icon.image=symbolImage(symbol ?? (verdict.severity == .calm ? "checkmark.circle.fill":verdict.severity == .busy ? "gauge.with.dots.needle.67percent":"exclamationmark.triangle.fill"),26,.regular);icon.contentTintColor=color
        case .strip: icon.image=symbolImage("circle.fill",9);icon.contentTintColor=color
        case .color: fill=field ?? look.palette.field(verdict.severity)
        }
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

// MARK: Ölçü görünümleri (yön başına bir yerleşim)

final class MetricView: NSView {
    let metric:Metric
    private let look=Look.current
    private let value:NSTextField,word:NSTextField
    private let bar=LevelBar(),trace=TraceView()
    init(_ metric:Metric) {
        self.metric=metric
        value=label("—",look.digits(look == .plain ? 14:look == .color ? 25:15,look == .color ? .bold:look == .plain ? .semibold:.medium))
        word=label("",look.font(look == .color ? 12.5:11.5),Vital.dim)
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        let title=label(metric.title,look.font(13,look == .color ? .semibold:.medium))
        for text in [title,value] {text.setContentCompressionResistancePriority(.required,for:.horizontal)}
        toolTip=metric.explanation
        switch look {
        case .plain:
            value.alignment = .right
            let row=hstack([symbolView(metric.symbol,15),vstack([title,word],spacing:1),spacer(),bar.size(width:64,height:5),value.size(width:70)],spacing:10)
            embed(row,12,0);size(width:BasePanel.width,height:47)
        case .color:
            let card=Surface();embed(card)
            let stack=vstack([hstack([title,spacer(),symbolView(metric.symbol,14,Vital.faint,box:18)]),value,word,bar.size(height:7)],spacing:2)
            stack.setCustomSpacing(10,after:word);embed(stack,14,13)
            for row in [stack.arrangedSubviews[0],bar] {row.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive=true}
        case .strip:
            value.alignment = .right
            let middle:NSView=metric == .disk ? bar:trace
            trace.ticks=3;trace.fillAlpha=0.10;trace.lineWidth=1.25
            let texts=vstack([title,word],spacing:1).size(width:88)
            for view in [hairline(),texts,middle,value] {view.translatesAutoresizingMaskIntoConstraints=false;addSubview(view)}
            let line=subviews[0]
            NSLayoutConstraint.activate([line.leadingAnchor.constraint(equalTo:leadingAnchor),line.trailingAnchor.constraint(equalTo:trailingAnchor),line.topAnchor.constraint(equalTo:topAnchor),
                texts.leadingAnchor.constraint(equalTo:leadingAnchor),texts.centerYAnchor.constraint(equalTo:centerYAnchor),
                middle.leadingAnchor.constraint(equalTo:leadingAnchor,constant:Self.stripStart),middle.widthAnchor.constraint(equalToConstant:Self.stripWidth),middle.centerYAnchor.constraint(equalTo:centerYAnchor),middle.heightAnchor.constraint(equalToConstant:metric == .disk ? 5:46),
                value.trailingAnchor.constraint(equalTo:trailingAnchor),value.centerYAnchor.constraint(equalTo:centerYAnchor)])
            size(width:BasePanel.width,height:46)
        }
        setAccessibilityElement(true);setAccessibilityRole(.staticText);setAccessibilityLabel(metric.title);setAccessibilityHelp(metric.explanation);setAccessibilityChildren([])
    }
    static let stripStart:CGFloat=96,stripWidth:CGFloat=154
    required init?(coder:NSCoder){fatalError()}
    func set(_ r:Reading) {
        let tint=look.palette.status(r.severity)
        if look == .strip {value.font=r.metric == .heat && r.value.first?.isLetter==true ? look.font(14,.medium):look.digits(15)}
        value.stringValue=r.value;value.textColor=r.severity == .calm ? Vital.text:tint
        word.stringValue=r.word
        bar.fraction=r.fraction;bar.tint=tint;bar.isHidden=look == .plain && r.fraction==nil
        if look == .strip {trace.color=tint;trace.ceiling=r.metric == .heat ? 105:100;trace.values=r.trace}
        setAccessibilityValue("\(r.value), \(r.word)")
    }
}

/// Uygulama satırları: simge, ad, bütün Mac'e oranı.
final class AppsView: NSView {
    private let look=Look.current
    private struct Row {let view:NSView,icon:NSImageView,name:NSTextField,bar:LevelBar,value:NSTextField}
    private var rows:[Row]=[]
    private let message=label("",Look.current.font(12.5),Vital.dim)
    private var icons:[String:NSImage]=[:]
    /// Çalışan uygulamanın simgesi. Mağaza görselleri örnek adlar için değiştirir.
    static var iconSource:(String)->NSImage? = { name in
        let web=name==Health.friendlyName("com.apple.WebKit")
        return NSWorkspace.shared.runningApplications.first{web ? $0.bundleIdentifier=="com.apple.Safari":$0.localizedName==name || $0.executableURL?.lastPathComponent==name}?.icon
    }
    init() {
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        let width=BasePanel.width-(look == .strip ? 0:24)
        let title=caption(L("En çok çalışan uygulamalar","Busiest apps"),color:Vital.dim)
        title.toolTip=L("Son birkaç saniyede bütün işlem gücünün ne kadarını kullandıkları. Yalnız sizin uygulamalarınız; kaydedilmez.","How much of your Mac's total computing power they used in the last few seconds. Your apps only; not saved.")
        rows=(0..<3).map{_ in
            let icon=NSImageView().size(width:18,height:18);icon.imageScaling = .scaleProportionallyUpOrDown;icon.setAccessibilityElement(false);icon.contentTintColor=Vital.faint
            let name=label("",look.font(13)),value=label("",look.digits(12.5,.medium),Vital.text);value.alignment = .right
            name.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
            let bar=LevelBar().size(width:64,height:look == .color ? 7:5)
            let line=hstack([icon,name,spacer(),bar,value.size(width:42)]).size(width:width,height:24)
            line.setAccessibilityElement(true);line.setAccessibilityRole(.staticText);line.setAccessibilityChildren([])
            return Row(view:line,icon:icon,name:name,bar:bar,value:value)
        }
        let box=vstack([message.size(height:24)]+rows.map{$0.view},spacing:2)
        // Satır sayısı değişince panel zıplamasın.
        box.size(width:width,height:76)
        let stack=vstack([title,box],spacing:5)
        if look == .strip {
            embed(vstack([hairline(width:BasePanel.width),stack],spacing:11))
        } else {let card=Surface();embed(card);embed(stack,12,11);widthAnchor.constraint(equalToConstant:BasePanel.width).isActive=true}
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ apps:[AppLoad]?) {
        let shown=apps ?? []
        message.isHidden = !shown.isEmpty
        message.stringValue=apps==nil ? L("Ölçülüyor…","Measuring…"):L("Şu an belirgin bir yük yok.","Nothing is using much power right now.")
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
    private let look=Look.current
    private var rows:[String:(NSView,NSTextField)]=[:]
    init(_ specs:[(String,String,String?)]) {
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        let width=BasePanel.width-(look == .strip ? 0:24)
        var views:[NSView]=[]
        for (key,title,hint) in specs {
            let value=label("—",look.digits(12.5,.medium));value.alignment = .right;value.setContentCompressionResistancePriority(.required,for:.horizontal)
            let name=label(title,look.font(12.5));name.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
            let line=hstack([name,spacer(),value]).size(width:width)
            let row:NSView
            if let hint {let note=label(hint,look.font(11.5),Vital.faint,wraps:true);note.preferredMaxLayoutWidth=width;note.size(width:width);row=vstack([line,note],spacing:1)} else {row=line}
            row.setAccessibilityElement(true);row.setAccessibilityRole(.staticText);row.setAccessibilityLabel(title);row.setAccessibilityChildren([])
            if let hint {row.setAccessibilityHelp(hint)}
            rows[key]=(row,value);views.append(row)
        }
        let stack=vstack(views,spacing:9)
        if look == .strip {embed(vstack([hairline(width:BasePanel.width),stack],spacing:11))}
        else {let card=Surface();embed(card);embed(stack,12,11);widthAnchor.constraint(equalToConstant:BasePanel.width).isActive=true}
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
    static var fullWidth:CGFloat {width+Look.current.inset*2}
    var actions=PanelActions()
    let look=Look.current
    let content=vstack([],spacing:12)
    /// Yalnız kayıt hatası gibi önemli durumlarda görünür.
    private let problem=label("",Look.current.font(12),Vital.alert,wraps:true)
    private var pauseButton:PillButton?
    private var detailsButton:PillButton?
    private(set) var paused=false
    private var ready=false
    private var headerView:NSView?
    private var headerGap:CGFloat {look == .color ? 16:14}
    private static let bottomInset:CGFloat=12

    func makeView(header:NSView) {
        view=FillView(Vital.background);headerView=header
        view.addSubview(header);view.addSubview(content);content.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([view.widthAnchor.constraint(equalToConstant:Self.fullWidth),
            header.topAnchor.constraint(equalTo:view.topAnchor),header.leadingAnchor.constraint(equalTo:view.leadingAnchor),header.trailingAnchor.constraint(equalTo:view.trailingAnchor),
            content.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:look.inset),content.topAnchor.constraint(equalTo:header.bottomAnchor,constant:headerGap),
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
        let bar=hstack([other,history,details,spacer(),pause,settings,quit],spacing:2).size(width:Self.width)
        if look == .strip {content.addArrangedSubview(vstack([hairline(width:Self.width),bar],spacing:8))} else {content.addArrangedSubview(bar)}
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
        let size=NSSize(width:Self.fullWidth,height:ceil(headerView.fittingSize.height+headerGap+content.fittingSize.height+Self.bottomInset))
        if abs(size.height-preferredContentSize.height)>0.5 || preferredContentSize.width != size.width {preferredContentSize=size}
    }
    @objc private func toggleDetails(){Prefs.panelDetails.toggle();applyDetails(Prefs.panelDetails);fitSize()}
    @objc private func openOther(){actions.open(!isNetwork)}
    @objc private func openHistory(){actions.history()}
    @objc private func openSettings(){actions.settings()}
    @objc private func togglePause(){actions.pause()}
    @objc private func quitApp(){actions.quit()}
}

/// İzin kapsadığı süre ("3 dk önce … şimdi").
func traceSpan()->String {
    let seconds=Series.capacity*Prefs.interval
    return seconds<120 ? L("\(seconds) sn önce","\(seconds) s ago"):L("\(seconds/60) dk önce","\(seconds/60) min ago")
}

// MARK: Sistem paneli

final class SystemPanel: BasePanel {
    private var header:StatusHeader!
    private let fieldTrace=TraceView()
    private let fieldValue=label("—",Look.current.digits(15,.semibold),.white)
    private let fieldBox=NSView()
    private lazy var metrics:[Metric:MetricView]=Dictionary(uniqueKeysWithValues:Metric.allCases.map{($0,MetricView($0))})
    private let list=vstack([])
    private var shown:[Metric]?
    private let axis=NSView()
    private var axisStart:NSTextField!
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
        if look == .color {
            fieldTrace.color=NSColor(white:1,alpha:0.9);fieldTrace.fillAlpha=0.16;fieldTrace.lineWidth=2;fieldTrace.size(height:54)
            let name=label(Metric.cpu.title,look.font(12.5,.medium),.white),row=hstack([name,spacer(),fieldValue])
            for v in [row,fieldTrace] as [NSView] {v.translatesAutoresizingMaskIntoConstraints=false;fieldBox.addSubview(v)}
            NSLayoutConstraint.activate([row.topAnchor.constraint(equalTo:fieldBox.topAnchor),row.leadingAnchor.constraint(equalTo:fieldBox.leadingAnchor,constant:look.inset),row.trailingAnchor.constraint(equalTo:fieldBox.trailingAnchor,constant:-look.inset),
                fieldTrace.topAnchor.constraint(equalTo:row.bottomAnchor,constant:2),fieldTrace.leadingAnchor.constraint(equalTo:fieldBox.leadingAnchor),fieldTrace.trailingAnchor.constraint(equalTo:fieldBox.trailingAnchor),fieldTrace.bottomAnchor.constraint(equalTo:fieldBox.bottomAnchor)])
            fieldBox.toolTip=Metric.cpu.explanation;fieldBox.setAccessibilityElement(true);fieldBox.setAccessibilityRole(.staticText);fieldBox.setAccessibilityLabel(Metric.cpu.title);fieldBox.setAccessibilityChildren([])
        }
        fieldTrace.setAccessibilityElement(false)
        header=StatusHeader(extra:look == .color ? fieldBox:nil,extraBleeds:true)
        makeView(header:header)
        if look == .plain {let card=Surface();card.embed(list);content.addArrangedSubview(card)} else {content.addArrangedSubview(list)}
        if look == .strip {
            axisStart=label("",look.font(11),Vital.faint);let now=label(L("şimdi","now"),look.font(11),Vital.faint)
            for view in [axisStart!,now] {view.translatesAutoresizingMaskIntoConstraints=false;axis.addSubview(view)}
            NSLayoutConstraint.activate([axisStart.leadingAnchor.constraint(equalTo:axis.leadingAnchor,constant:MetricView.stripStart),now.trailingAnchor.constraint(equalTo:axis.leadingAnchor,constant:MetricView.stripStart+MetricView.stripWidth),axisStart.topAnchor.constraint(equalTo:axis.topAnchor,constant:3),now.topAnchor.constraint(equalTo:axis.topAnchor,constant:3)])
            axis.setAccessibilityElement(false);content.setCustomSpacing(0,after:list);content.addArrangedSubview(axis.size(width:Self.width,height:18))
        }
        content.addArrangedSubview(apps);content.addArrangedSubview(details)
        addFooter();arrange();refreshHeader()
    }
    override func applyDetails(_ shown:Bool){super.applyDetails(shown);details.show(shown)}
    override func refreshHeader() {
        if paused {header?.set(Self.pausedVerdict,symbol:"pause.circle.fill",tint:Vital.faint)}
        else {header?.set(verdict ?? Verdict(severity:.calm,headline:L("Ölçüm bekleniyor","Waiting for a reading"),detail:L("İlk değerler birkaç saniye içinde gelir.","The first values arrive in a few seconds.")),symbol:verdict==nil ? "hourglass":nil)}
    }
    /// Seçili ölçüleri yerleştirir; yalnız seçim değişince yeniden kurulur.
    private func arrange() {
        let wanted=Metric.allCases.filter{Prefs.panelMetrics.contains($0)}
        guard wanted != shown else {return}
        shown=wanted
        list.arrangedSubviews.forEach{list.removeArrangedSubview($0);$0.removeFromSuperview()}
        let views=wanted.map{metrics[$0]!}
        switch look {
        case .plain:
            for (i,view) in views.enumerated() {
                if i>0 {let line=hstack([NSView().size(width:44,height:1),hairline(width:Self.width-44)],spacing:0);list.addArrangedSubview(line)}
                list.addArrangedSubview(view)
            }
        case .strip: views.forEach{list.addArrangedSubview($0)}
        case .color:
            list.spacing=10
            var rest=views.filter{$0.metric != .cpu} // İşlemci renk alanının içinde.
            // Tek sayıda ölçüde ilki tam genişlik; boş köşe kalmaz.
            if rest.count%2==1 {let first=rest.removeFirst();fix(first,Self.width);list.addArrangedSubview(first)}
            while !rest.isEmpty {let pair=Array(rest.prefix(2));rest.removeFirst(2);pair.forEach{fix($0,(Self.width-10)/2)};list.addArrangedSubview(hstack(pair,spacing:10,align:.top))}
        }
        (list.superview === content ? list:list.superview)?.show(!views.isEmpty)
        axis.show(wanted.contains{$0 != .disk})
    }
    private func fix(_ view:NSView,_ width:CGFloat) {
        view.constraints.filter{$0.identifier=="tile"}.forEach{$0.isActive=false}
        let c=view.widthAnchor.constraint(equalToConstant:width);c.identifier="tile";c.isActive=true
    }
    func update(_ sample:Snapshot,traces:Traces) {
        _ = view
        arrange()
        let thermal=thermalLevel(),interval=Prefs.interval,threshold=Prefs.loadThreshold
        let friendly=sample.liveApps.map(Health.friendly)
        verdict=Health.evaluate(sample,sustainedCPU:Health.sustained(traces.cpu.values,interval:interval),apps:Prefs.liveApps ? friendly ?? []:[],thermal:thermal,threshold:threshold)
        refreshHeader()
        for metric in shown ?? [] {metrics[metric]?.set(Health.reading(metric,sample,traces:traces,thermal:thermal,threshold:threshold,interval:interval))}
        if look == .color {
            let r=Health.reading(.cpu,sample,traces:traces,thermal:thermal,threshold:threshold,interval:interval)
            fieldTrace.values=r.trace;fieldValue.stringValue=r.value;fieldBox.setAccessibilityValue("\(r.value), \(r.word)")
            fieldTrace.isHidden = !Prefs.panelMetrics.contains(.cpu);fieldBox.isHidden=fieldTrace.isHidden
        }
        axisStart?.stringValue=traceSpan()
        apps.show(Prefs.liveApps)
        if Prefs.liveApps {apps.set(friendly)}
        details.set("split",sample.cpuUser.flatMap{user in sample.cpuSystem.map{L("uygulamalar \(pct(user)) · macOS \(pct($0))","apps \(pct(user)) · macOS \(pct($0))")}} ?? "—")
        details.set("pressure",pressureText(sample.pressure))
        details.set("ram",sample.memoryValid ? localNumber(gib(sample.ramUsed))+" / "+memoryText(sample.ramTotal):"—")
        details.set("compressed",memoryText(sample.compressed));details.set("swap",memoryText(sample.swap))
        details.set("fans",sample.fans.isEmpty ? nil:sample.fans.map{$0.0.map{String(format:"%.0f",$0)} ?? "—"}.joined(separator:" / ")+L(" devir/dk"," RPM"))
        details.set("sensor",sample.sensors ? sample.temperature.map{String(format:"%.0f °C",$0)} ?? "—":nil)
        showStatus(sample);fitSize()
    }
}

// MARK: Ağ paneli

/// "Bugün ↓ 3,4 GB ↑ 212 MB" satırları ya da kartları.
private final class PeriodView: NSView {
    let title:NSTextField,down:NSTextField,up:NSTextField
    private let look=Look.current
    init(_ name:String,tip:String,width:CGFloat,tile:Bool) {
        title=label(name,look.font(13,tile ? .semibold:.medium),tile ? Vital.dim:Vital.text)
        down=label("—",look.digits(tile ? 15:12.5,tile ? .bold:.medium),tile ? Vital.text:Vital.down)
        up=label("—",look.digits(12.5,.medium),tile ? Vital.dim:Vital.up)
        super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false;toolTip=tip
        if tile {
            let card=Surface();embed(card);embed(vstack([title,down,up],spacing:3),10,11);size(width:width)
        } else {
            for field in [down,up] {field.alignment = .right;field.setContentCompressionResistancePriority(.required,for:.horizontal)}
            embed(hstack([title,spacer(),down.size(width:92),up.size(width:92)],spacing:4),0,0);size(width:width,height:look == .plain ? 36:30)
        }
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
    private var header:StatusHeader!
    private let downValue:NSTextField,upValue:NSTextField
    private let downTrace=TraceView(),upTrace=TraceView()
    private var periods:[String:PeriodView]=[:]
    private var detailBox:NSView!
    private var axisStart:NSTextField?
    private var sentence:(String,String)?

    init() {
        let look=Look.current,ink:NSColor=look == .color ? .white:Vital.text
        let font=look == .strip ? look.digits(15):look.digits(look == .color ? 27:22,look == .color ? .bold:.semibold)
        downValue=label("—",font,ink);upValue=label("—",font,ink)
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder){fatalError()}

    private func speedBlock(_ title:String,_ arrow:String,_ value:NSTextField,_ color:NSColor)->NSView {
        let name=label(title,look.font(12.5,.medium),look == .color ? .white:Vital.dim)
        let block=vstack([hstack([symbolView(arrow,12,color,box:16),name],spacing:4),value],spacing:2)
        block.setAccessibilityElement(true);block.setAccessibilityRole(.staticText);block.setAccessibilityLabel(title);block.setAccessibilityChildren([]);return block
    }
    override func loadView() {
        let downTitle=L("İndirme","Download"),upTitle=L("Gönderme","Upload")
        for trace in [downTrace,upTrace] {trace.ceiling=nil;trace.floorValue=8_000;trace.setAccessibilityElement(false)}
        downTrace.color=Vital.down;downTrace.mirrorColor=Vital.up;upTrace.color=Vital.up
        let day=[("today",L("Bugün","Today"),L("Bugün Nabız açıkken geçen veri.","Data used today while Nabız was open.")),
                 ("week",L("Son 7 gün","Last 7 days"),L("Bugün dahil, yalnız Nabız'ın açık olduğu süreler.","Including today; only while Nabız was open.")),
                 ("month",L("Bu ay","This month"),L("Bu takvim ayında, yalnız Nabız açıkken.","This calendar month; only while Nabız was open."))]
        let extra=[("average",L("Ortalama hız","Average speed"),L("Grafiğin kapsadığı dakikaların ortalaması.","Average over the minutes in the graph.")),
                   ("peak",L("En yüksek hız","Highest speed"),L("Nabız açıldığından beri.","Since Nabız was opened.")),
                   ("total",L("Toplam","All time"),L("Kayıtlı bütün günler.","All recorded days."))]
        func rows(_ specs:[(String,String,String)],width:CGFloat)->[NSView] {
            specs.map{key,name,tip in let v=PeriodView(name,tip:tip,width:width,tile:false);periods[key]=v;return v}
        }
        switch look {
        case .plain:
            header=StatusHeader();makeView(header:header)
            downTrace.mirror=[]
            let speeds=hstack([speedBlock(downTitle,"arrow.down",downValue,Vital.down),speedBlock(upTitle,"arrow.up",upValue,Vital.up)],spacing:0,align:.top)
            speeds.distribution = .fillEqually;speeds.size(width:Self.width-24)
            let hero=Surface();hero.embed(vstack([speeds,downTrace.size(width:Self.width-24,height:84)],spacing:10),12,12);content.addArrangedSubview(hero)
            content.addArrangedSubview(card(rows(day,width:Self.width-24)));detailBox=card(rows(extra,width:Self.width-24))
        case .color:
            downTrace.color = .white;downTrace.mirrorColor=NSColor(white:1,alpha:0.75);downTrace.axisColor=NSColor(white:1,alpha:0.5);downTrace.mirror=[];downTrace.fillAlpha=0.16;downTrace.lineWidth=2
            let speeds=hstack([speedBlock(downTitle,"arrow.down",downValue,.white),speedBlock(upTitle,"arrow.up",upValue,.white)],spacing:0,align:.top)
            speeds.distribution = .fillEqually
            let block=NSView();for v in [speeds,downTrace] as [NSView] {v.translatesAutoresizingMaskIntoConstraints=false;block.addSubview(v)}
            NSLayoutConstraint.activate([speeds.topAnchor.constraint(equalTo:block.topAnchor),speeds.leadingAnchor.constraint(equalTo:block.leadingAnchor,constant:look.inset),speeds.trailingAnchor.constraint(equalTo:block.trailingAnchor,constant:-look.inset),
                downTrace.topAnchor.constraint(equalTo:speeds.bottomAnchor,constant:12),downTrace.leadingAnchor.constraint(equalTo:block.leadingAnchor),downTrace.trailingAnchor.constraint(equalTo:block.trailingAnchor),downTrace.heightAnchor.constraint(equalToConstant:92),downTrace.bottomAnchor.constraint(equalTo:block.bottomAnchor,constant:-10)])
            header=StatusHeader(extra:block,extraBleeds:true);makeView(header:header)
            let tiles=day.map{key,name,tip->NSView in let v=PeriodView(name,tip:tip,width:(Self.width-16)/3,tile:true);periods[key]=v;return v}
            content.addArrangedSubview(hstack(tiles,spacing:8,align:.top));detailBox=card(rows(extra,width:Self.width-24))
        case .strip:
            header=StatusHeader();makeView(header:header)
            let lanes=vstack([lane(downTitle,downTrace,downValue),lane(upTitle,upTrace,upValue)])
            content.addArrangedSubview(lanes);content.setCustomSpacing(3,after:lanes)
            let start=label("",look.font(11),Vital.faint);axisStart=start
            content.addArrangedSubview(hstack([NSView().size(width:MetricView.stripStart,height:1),start,spacer(),label(L("şimdi","now"),look.font(11),Vital.faint),NSView().size(width:Self.width-MetricView.stripStart-MetricView.stripWidth,height:1)],spacing:0).size(width:Self.width))
            func table(_ specs:[(String,String,String)])->NSView {vstack(rows(specs,width:Self.width).flatMap{[hairline(width:Self.width),$0]})}
            content.addArrangedSubview(table(day));detailBox=table(extra)
        }
        content.addArrangedSubview(detailBox)
        let note=label(L("Wi‑Fi ve Ethernet birlikte; yalnız Nabız açıkken ölçülür.","Wi‑Fi and Ethernet together; measured only while Nabız is open."),look.font(11.5),Vital.faint,wraps:true)
        note.preferredMaxLayoutWidth=Self.width;content.addArrangedSubview(note.size(width:Self.width))
        addFooter();refreshHeader()
    }
    private func card(_ rows:[NSView])->NSView {
        var views:[NSView]=[]
        for (i,row) in rows.enumerated() {if i>0 && look == .plain {views.append(hairline(width:Self.width-24))};views.append(row)}
        let surface=Surface();surface.embed(vstack(views),12,look == .plain ? 2:8);return surface
    }
    private func lane(_ title:String,_ trace:TraceView,_ value:NSTextField)->NSView {
        let row=NSView().size(width:Self.width,height:64),line=hairline(),name=label(title,look.font(13,.medium))
        trace.ticks=3;trace.fillAlpha=0.10;trace.lineWidth=1.25
        let number=vstack([value],align:.trailing);value.font=look.digits(13)
        for view in [line,name,trace,number] as [NSView] {view.translatesAutoresizingMaskIntoConstraints=false;row.addSubview(view)}
        NSLayoutConstraint.activate([line.leadingAnchor.constraint(equalTo:row.leadingAnchor),line.trailingAnchor.constraint(equalTo:row.trailingAnchor),line.topAnchor.constraint(equalTo:row.topAnchor),
            name.leadingAnchor.constraint(equalTo:row.leadingAnchor),name.centerYAnchor.constraint(equalTo:row.centerYAnchor),
            trace.leadingAnchor.constraint(equalTo:row.leadingAnchor,constant:MetricView.stripStart),trace.widthAnchor.constraint(equalToConstant:MetricView.stripWidth),trace.topAnchor.constraint(equalTo:row.topAnchor),trace.bottomAnchor.constraint(equalTo:row.bottomAnchor),
            number.trailingAnchor.constraint(equalTo:row.trailingAnchor),number.centerYAnchor.constraint(equalTo:row.centerYAnchor)])
        row.setAccessibilityElement(true);row.setAccessibilityRole(.staticText);row.setAccessibilityLabel(title);row.setAccessibilityChildren([])
        return row
    }
    override func applyDetails(_ shown:Bool){super.applyDetails(shown);detailBox.show(shown)}
    override func refreshHeader() {
        let text=sentence ?? Health.network(down:nil,up:nil),field=look.palette.networkField.color
        if paused {header?.set(Self.pausedVerdict,symbol:"pause.circle.fill",tint:Vital.faint,field:field)}
        else {header?.set(Verdict(severity:.calm,headline:text.0,detail:text.1,action:nil),symbol:"network",tint:Vital.down,field:field)}
    }
    func update(_ sample:Snapshot,traces:Traces) {
        _ = view
        sentence=Health.network(down:sample.download,up:sample.upload);refreshHeader()
        downValue.stringValue=speed(sample.download);upValue.stringValue=speed(sample.upload)
        for value in [downValue,upValue] {(value.superview as? NSStackView)?.setAccessibilityValue(value.stringValue);value.superview?.superview?.setAccessibilityValue(value.stringValue)}
        downTrace.values=traces.down.values
        if look == .strip {upTrace.values=traces.up.values} else {downTrace.mirror=traces.up.values}
        axisStart?.stringValue=traceSpan()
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
