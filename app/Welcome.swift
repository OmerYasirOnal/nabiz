import AppKit

/// İlk açılış: tek ekran, tek soru. Kapatmak ya da "Geç" sade varsayılanları olduğu gibi bırakır.
/// Yalnız yeni kurulumda görünür (Prefs.prepare); güncelleme yapan kullanıcı görmez.
final class WelcomeController:NSWindowController,NSWindowDelegate {
    struct Choice {
        let title:String,note:String,items:[MenuItem],network:Bool
        static var all:[Choice] {[
            Choice(title:L("Yalnız durum","Status only"),note:L("Küçük bir simge. Dikkat gerekince turuncu olur.","A small icon that turns orange when something needs attention."),items:[.status],network:false),
            Choice(title:L("Durum ve işlemci","Status and processor"),note:L("Simgenin yanında ne kadar çalıştığını da gösterir.","Also shows how hard your Mac is working."),items:[.status,.cpu],network:false),
            Choice(title:L("Daha çok bilgi","More detail"),note:L("İşlemci, bellek ve internet hızı.","Processor, memory and internet speed."),items:[.cpu,.memory],network:true),
        ]}
    }
    static let width:CGFloat=400
    private let look=Look.current
    private let choices=Choice.all
    private var cards:[ChoiceCard]=[]
    private let login=PulseSwitch()
    /// true: kullanıcı seçimini onayladı; false: geçti ya da pencereyi kapattı.
    var onDone:((Bool)->Void)?
    private var finished=false

    init() {
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:Self.width+56,height:400),styleMask:[.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title=L("Nabız'a hoş geldiniz","Welcome to Nabız");window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true;window.isReleasedWhenClosed=false
        let background=FillView(Vital.background);window.contentView=background
        super.init(window:window);window.delegate=self
        let mark=NSImageView(image:NabizMark.image(size:40)).size(width:40,height:40);mark.setAccessibilityElement(false)
        let title=label(L("Mac'iniz nasıl, bir bakışta görün","See how your Mac is doing at a glance"),look.font(20,.semibold),wraps:true)
        let text=label(L("Nabız ekranın üstündeki menü çubuğunda durur. Tıklayınca Mac'inizin iyi olup olmadığını, değilse ne yapabileceğinizi söyler.","Nabız lives in the menu bar at the top of your screen. Click it to see whether your Mac is fine and, if not, what you can do."),look.font(13),Vital.dim,wraps:true)
        for field in [title,text] {field.preferredMaxLayoutWidth=Self.width;field.size(width:Self.width)}
        cards=choices.enumerated().map{index,choice in ChoiceCard(choice,index:index,target:self,action:#selector(choose(_:)))}
        let group=vstack(cards,spacing:8);group.setAccessibilityElement(true);group.setAccessibilityRole(.radioGroup);group.setAccessibilityLabel(L("Menü çubuğunda ne görünsün?","What should the menu bar show?"))
        login.setAccessibilityLabel(L("Mac açılınca başlat","Start with your Mac"));login.target=self;login.action=#selector(toggleLogin)
        let loginRow=hstack([label(L("Mac açılınca başlat","Start with your Mac"),look.font(13)),spacer(),login]).size(width:Self.width)
        let skip=PillButton(title:L("Geç","Skip"),tip:L("Hazır ayarlarla başla","Start with the defaults"),kind:.quiet,target:self,action:#selector(skipTapped));skip.keyEquivalent="\u{1b}"
        let done=PillButton(title:L("Başla","Get started"),tip:L("Seçimi kaydet ve paneli aç","Save your choice and open the panel"),kind:.primary,target:self,action:#selector(doneTapped));done.keyEquivalent="\r"
        let note=label(L("Veriler bu Mac'ten çıkmaz. Hepsi Ayarlar'dan değişir.","Data never leaves this Mac. Change anything later in Settings."),look.font(11.5),Vital.faint,wraps:true);note.preferredMaxLayoutWidth=230
        let root=vstack([mark,title,text,label(L("Menü çubuğunda ne görünsün?","What should the menu bar show?"),look.font(13,.semibold)),group,loginRow,hstack([note.size(width:230),spacer(),skip,done]).size(width:Self.width)],spacing:16)
        root.setCustomSpacing(8,after:title);root.setCustomSpacing(8,after:root.arrangedSubviews[3])
        background.embed(root,28,40)
        window.setContentSize(background.fittingSize);select(1)
    }
    required init?(coder:NSCoder){fatalError()}
    private(set) var selected=1
    private func select(_ index:Int){selected=index;for (i,card) in cards.enumerated() {card.state=i==index ? .on:.off}}
    @objc private func choose(_ sender:NSButton){select(sender.tag)}
    @objc private func toggleLogin(){changeLogin(login.state == .on,window:window);login.state=LoginItem.enabled || LoginItem.needsApproval ? .on:.off}
    @objc private func doneTapped() {
        let choice=choices[selected]
        Prefs.menuItems=choice.items;Prefs.networkMode=choice.network ? 1:0
        finish(true)
    }
    @objc private func skipTapped(){finish(false)}
    private func finish(_ chosen:Bool) {
        guard !finished else {return}
        finished=true;Prefs.welcomePending=false;window?.close();onDone?(chosen)
    }
    func windowWillClose(_ notification:Notification){finish(false)}
}

/// Seçenek kartı: menü çubuğundaki gerçek görünüm, ad ve kısa açıklama.
private final class ChoiceCard: NSButton {
    private let look=Look.current
    init(_ choice:WelcomeController.Choice,index:Int,target:AnyObject?,action:Selector) {
        super.init(frame:.zero);title="";isBordered=false;setButtonType(.pushOnPushOff);tag=index;self.target=target;self.action=action
        focusRingType = .exterior;size(width:WelcomeController.width,height:58)
        setAccessibilityRole(.radioButton);setAccessibilityLabel(choice.title);setAccessibilityHelp(choice.note)
        let meter=MenuMeter();meter.items=choice.items.map{MenuMeter.Item(kind:$0,value:$0 == .status ? nil:$0 == .cpu ? 24:61)}
        var shown:[NSView]=[meter]
        if choice.network {let net=MenuMeter();net.section = .network;net.traffic=localNumber(pairTraffic(4_600_000,96_000));shown.append(net)}
        for view in shown {view.setContentHuggingPriority(.required,for:.horizontal);view.size(height:22)}
        let note=label(choice.note,look.font(11.5),Vital.dim,wraps:true);note.preferredMaxLayoutWidth=215;note.size(width:215)
        let row=hstack([vstack([label(choice.title,look.font(13,.medium)),note],spacing:1),spacer(),hstack(shown,spacing:8)],spacing:10)
        embed(row,14,0);setAccessibilityChildren([])
    }
    required init?(coder:NSCoder){fatalError()}
    override func hitTest(_ point:NSPoint)->NSView? {super.hitTest(point)==nil ? nil:self}
    override var state:NSControl.StateValue {didSet{needsDisplay=true}}
    private var shape:NSBezierPath {let r=max(5,look.radius);return NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:r,yRadius:r)}
    override func draw(_ dirtyRect:NSRect) {
        let on=state == .on,path=shape
        Vital.surface.setFill();path.fill()
        (on ? Vital.cpu:Vital.line).setStroke();path.lineWidth=on ? 2:1;path.stroke()
    }
    override func drawFocusRingMask(){shape.fill()}
    override var focusRingMaskBounds:NSRect {bounds}
}
