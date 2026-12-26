import AppKit

// Görsel yönler. Üç yön aynı bilgiyi ve aynı denetimleri kullanır; renk, yazı ve yerleşim değişir.
// Seçim yapılana kadar varsayılan `.plain`; diğerleri yalnız geliştirici önizlemesinde (--look plain|color|strip).

enum Look:String,CaseIterable {
    /// Sade: sistemle bütün, satır satır liste.
    case plain
    /// Renk: durumu söyleyen renk alanı ve büyük kartlar.
    case color
    /// Şerit: ortak zaman eksenli kayıt şeritleri.
    case strip

    static var current:Look = {
        let arguments=CommandLine.arguments
        if let index=arguments.firstIndex(of:"--look"),index+1<arguments.count,let look=Look(rawValue:arguments[index+1]) {return look}
        return .plain
    }()

    var palette:Palette {
        switch self {
        case .plain: return .plain
        case .color: return .color
        case .strip: return .strip
        }
    }
    var inset:CGFloat { self == .strip ? 18:16 }
    var radius:CGFloat { switch self {case .plain: return 10; case .color: return 16; case .strip: return 0} }

    func font(_ size:CGFloat,_ weight:NSFont.Weight = .regular)->NSFont {
        self == .color ? Self.design(.rounded,size,weight):.systemFont(ofSize:size,weight:weight)
    }
    /// Değişen rakamlar satırı oynatmasın diye eşit genişlikte.
    func digits(_ size:CGFloat,_ weight:NSFont.Weight = .medium)->NSFont {
        switch self {
        case .plain: return .monospacedDigitSystemFont(ofSize:size,weight:weight)
        case .color: return Self.design(.rounded,size,weight,base:.monospacedDigitSystemFont(ofSize:size,weight:weight))
        case .strip: return .monospacedSystemFont(ofSize:size,weight:weight)
        }
    }
    private static func design(_ design:NSFontDescriptor.SystemDesign,_ size:CGFloat,_ weight:NSFont.Weight,base:NSFont?=nil)->NSFont {
        let base=base ?? .systemFont(ofSize:size,weight:weight)
        return base.fontDescriptor.withDesign(design).flatMap{NSFont(descriptor:$0,size:size)} ?? base
    }
}

/// Açık ve koyu değerler yan yana; HealthTests yazı kontrastını ikisinde de denetler.
struct Tone {
    let light:UInt32,dark:UInt32
    let color:NSColor
    init(_ light:UInt32,_ dark:UInt32) {
        self.light=light;self.dark=dark
        color=NSColor(name:nil){$0.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? Tone.rgb(dark):Tone.rgb(light)}
    }
    static func rgb(_ hex:UInt32)->NSColor {
        NSColor(srgbRed:CGFloat((hex>>16)&255)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
    }
    static func luminance(_ hex:UInt32)->Double {
        func channel(_ value:UInt32)->Double {let c=Double(value&255)/255;return c<=0.04045 ? c/12.92:pow((c+0.055)/1.055,2.4)}
        return 0.2126*channel(hex>>16)+0.7152*channel(hex>>8)+0.0722*channel(hex)
    }
    static func contrast(_ a:UInt32,_ b:UInt32)->Double {
        let x=luminance(a),y=luminance(b);return (max(x,y)+0.05)/(min(x,y)+0.05)
    }
}

struct Palette {
    let background:Tone,surface:Tone,line:Tone
    let text:Tone,dim:Tone,faint:Tone
    /// Seçili denetim ve iz çizgisi; `onAccent` üstündeki yazı.
    let accent:Tone,onAccent:Tone
    let busy:Tone,attention:Tone
    let down:Tone,up:Tone
    /// `.color` yönünün durum alanı (üstündeki yazı beyaz).
    let calmField:Tone,busyField:Tone,attentionField:Tone,networkField:Tone

    func status(_ severity:Severity)->NSColor { switch severity {case .calm: return accent.color; case .busy: return busy.color; case .attention: return attention.color} }
    func field(_ severity:Severity)->NSColor { switch severity {case .calm: return calmField.color; case .busy: return busyField.color; case .attention: return attentionField.color} }

    private static let fields=(Tone(0x0B6A50,0x0E5E48),Tone(0x9A4F00,0x8A4700),Tone(0xB0301F,0x9E2B1C),Tone(0x1F55A5,0x1D4A8E))
    private init(_ background:Tone,_ surface:Tone,_ line:Tone,_ text:Tone,_ dim:Tone,_ faint:Tone,_ accent:Tone,_ onAccent:Tone,_ down:Tone,_ up:Tone) {
        self.background=background;self.surface=surface;self.line=line;self.text=text;self.dim=dim;self.faint=faint
        self.accent=accent;self.onAccent=onAccent;self.down=down;self.up=up
        busy=Tone(0x8F5200,0xFFB648);attention=Tone(0xBF2F20,0xFF8375)
        (calmField,busyField,attentionField,networkField)=Self.fields
    }
    static let plain=Palette(Tone(0xF3F3F5,0x1E1F21),Tone(0xFFFFFF,0x2A2B2E),Tone(0xE1E1E6,0x3B3C40),Tone(0x1B1C1E,0xF3F3F5),Tone(0x54555B,0xBDBEC4),Tone(0x64656C,0xA0A1A9),
                             Tone(0x0B7455,0x46D39A),Tone(0xFFFFFF,0x06251A),Tone(0x1D5FB4,0x74B4FF),Tone(0xA8480F,0xFFA06B))
    static let color=Palette(Tone(0xFFFFFF,0x17191C),Tone(0xF1F4F3,0x24282B),Tone(0xDDE3E1,0x363B3F),Tone(0x15211D,0xF2F6F4),Tone(0x4B5954,0xB9C3BF),Tone(0x5B6964,0x9DA8A4),
                             Tone(0x0B6A50,0x4AD6A6),Tone(0xFFFFFF,0x06251A),Tone(0x1F55A5,0x7DB6FF),Tone(0x9C4A12,0xFFA873))
    static let strip=Palette(Tone(0xF8FAFB,0x121518),Tone(0xF8FAFB,0x121518),Tone(0xDCE3E7,0x2A3137),Tone(0x12181C,0xEDF2F4),Tone(0x4A565D,0xB0BBC1),Tone(0x5C6970,0x929EA5),
                             Tone(0x08704E,0x3ED598),Tone(0xFFFFFF,0x04231A),Tone(0x1B5CB0,0x6FB3FF),Tone(0xA4450E,0xFF9C66))
}

/// Görünümlerin kullandığı renk adları; seçili yöne bağlıdır.
enum Vital {
    private static var p:Palette {Look.current.palette}
    static var background:NSColor {p.background.color}
    static var surface:NSColor {p.surface.color}
    static var line:NSColor {p.line.color}
    static var text:NSColor {p.text.color}
    static var dim:NSColor {p.dim.color}
    static var faint:NSColor {p.faint.color}
    static var cpu:NSColor {p.accent.color}
    static var onAccent:NSColor {p.onAccent.color}
    static var heat:NSColor {p.busy.color}
    static var alert:NSColor {p.attention.color}
    static var down:NSColor {p.down.color}
    static var up:NSColor {p.up.color}
    /// Uygulama simgesiyle aynı işaret renkleri.
    static let markStart=Tone.rgb(0x1FB980),markEnd=Tone.rgb(0x2E9BE6)
}

// MARK: Yerleşim yardımcıları

func label(_ text:String="",_ font:NSFont,_ color:NSColor=Vital.text,wraps:Bool=false)->NSTextField {
    let field=wraps ? NSTextField(wrappingLabelWithString:text):NSTextField(labelWithString:text)
    field.font=font;field.textColor=color;field.isSelectable=false
    if !wraps {field.lineBreakMode = .byTruncatingTail}
    return field
}
func vstack(_ views:[NSView],spacing:CGFloat=0,align:NSLayoutConstraint.Attribute = .leading)->NSStackView {
    let stack=NSStackView(views:views);stack.orientation = .vertical;stack.alignment=align;stack.spacing=spacing;return stack
}
func hstack(_ views:[NSView],spacing:CGFloat=8,align:NSLayoutConstraint.Attribute = .centerY)->NSStackView {
    let stack=NSStackView(views:views);stack.orientation = .horizontal;stack.alignment=align;stack.spacing=spacing;return stack
}
func spacer()->NSView {
    let view=NSView();view.setContentHuggingPriority(.init(1),for:.horizontal);view.setContentCompressionResistancePriority(.init(1),for:.horizontal);return view
}
extension NSView {
    @discardableResult func size(width:CGFloat?=nil,height:CGFloat?=nil)->Self {
        translatesAutoresizingMaskIntoConstraints=false
        if let width {widthAnchor.constraint(equalToConstant:width).isActive=true}
        if let height {heightAnchor.constraint(equalToConstant:height).isActive=true}
        return self
    }
    func show(_ shown:Bool){if isHidden==shown {isHidden = !shown}}
    /// Alt görünümü kenarlara sabitler.
    func embed(_ child:NSView,_ x:CGFloat=0,_ y:CGFloat=0) {
        child.translatesAutoresizingMaskIntoConstraints=false;addSubview(child)
        NSLayoutConstraint.activate([child.leadingAnchor.constraint(equalTo:leadingAnchor,constant:x),child.trailingAnchor.constraint(equalTo:trailingAnchor,constant:-x),child.topAnchor.constraint(equalTo:topAnchor,constant:y),child.bottomAnchor.constraint(equalTo:bottomAnchor,constant:-y)])
    }
}
func symbolImage(_ name:String,_ size:CGFloat,_ weight:NSFont.Weight = .medium)->NSImage? {
    NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(.init(pointSize:size,weight:weight))
}
func symbolView(_ name:String,_ size:CGFloat,_ color:NSColor=Vital.dim,box:CGFloat=22)->NSImageView {
    let view=NSImageView();view.image=symbolImage(name,size);view.contentTintColor=color;view.setAccessibilityElement(false)
    return view.size(width:box,height:box)
}

// MARK: Ortak yüzeyler

/// Tek renk zemin; açık/koyu değişince kendiliğinden yenilenir.
class FillView: NSView {
    var fill:NSColor {didSet{needsDisplay=true}}
    var radius:CGFloat {didSet{needsDisplay=true}}
    init(_ fill:NSColor,radius:CGFloat=0){self.fill=fill;self.radius=radius;super.init(frame:.zero);wantsLayer=true}
    required init?(coder:NSCoder){fatalError()}
    override var wantsUpdateLayer:Bool {true}
    override var isFlipped:Bool {true}
    override func updateLayer(){layer?.backgroundColor=fill.cgColor;layer?.cornerRadius=radius;layer?.cornerCurve = .continuous}
}
final class Surface: FillView {
    init(){super.init(Look.current == .strip ? .clear:Vital.surface,radius:Look.current.radius);translatesAutoresizingMaskIntoConstraints=false}
    required init?(coder:NSCoder){fatalError()}
}
func hairline(width:CGFloat?=nil)->NSView { FillView(Vital.line).size(width:width,height:1) }

/// Bölüm başlığı: normal yazım, büyük harf dizisi yok.
func caption(_ text:String,color:NSColor=Vital.dim)->NSTextField { label(text,Look.current.font(12,.semibold),color) }

/// Son ölçümlerin izi. `mirror` verilirse ikinci seri eksenin altına çizilir.
final class TraceView: NSView {
    var values:[Double]=[] {didSet{needsDisplay=true}}
    var mirror:[Double]? {didSet{needsDisplay=true}}
    var color:NSColor=Vital.cpu {didSet{needsDisplay=true}}
    var mirrorColor:NSColor=Vital.up
    var axisColor:NSColor=Vital.line
    /// Sabit üst sınır (yüzdeler için 100). nil ise görünen en yüksek değere göre ölçeklenir.
    var ceiling:Double?=100
    var floorValue:Double=1
    var fillAlpha:CGFloat=0.12
    var lineWidth:CGFloat=1.5
    /// Eşit aralıklı dikey zaman çizgisi sayısı.
    var ticks=0
    override var isFlipped:Bool {false}
    override func draw(_ dirtyRect:NSRect) {
        let rect=bounds.insetBy(dx:0,dy:2)
        if ticks>0 {
            Vital.line.setFill()
            for i in 0...ticks {NSRect(x:min(bounds.maxX-1,bounds.width*CGFloat(i)/CGFloat(ticks)),y:0,width:1,height:bounds.height).fill()}
        }
        if let mirror {
            axisColor.setFill();NSRect(x:rect.minX,y:rect.midY-0.5,width:rect.width,height:1).fill()
            plot(values,in:NSRect(x:rect.minX,y:rect.midY+1,width:rect.width,height:rect.height/2-1),color:color,flip:false)
            plot(mirror,in:NSRect(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height/2-1),color:mirrorColor,flip:true)
        } else {plot(values,in:rect,color:color,flip:false)}
    }
    private func plot(_ data:[Double],in rect:NSRect,color:NSColor,flip:Bool) {
        guard data.count>1 else {return}
        let top=ceiling ?? max(floorValue,(data.max() ?? 0)*1.15)
        let step=rect.width/CGFloat(Series.capacity-1),start=rect.maxX-step*CGFloat(data.count-1)
        func point(_ i:Int)->NSPoint {
            let f=CGFloat(min(1,max(0,data[i]/top)))
            return NSPoint(x:start+step*CGFloat(i),y:flip ? rect.maxY-rect.height*f:rect.minY+rect.height*f)
        }
        let line=NSBezierPath();line.move(to:point(0))
        for i in 1..<data.count {line.line(to:point(i))}
        if fillAlpha>0 {
            let area=line.copy() as! NSBezierPath,base=flip ? rect.maxY:rect.minY
            area.line(to:NSPoint(x:rect.maxX,y:base));area.line(to:NSPoint(x:start,y:base));area.close()
            color.withAlphaComponent(fillAlpha).setFill();area.fill()
        }
        color.setStroke();line.lineWidth=lineWidth;line.lineCapStyle = .round;line.lineJoinStyle = .round;line.stroke()
    }
}

/// Doluluk çubuğu.
final class LevelBar: NSView {
    var fraction:Double? {didSet{needsDisplay=true}}
    var tint:NSColor=Vital.cpu {didSet{needsDisplay=true}}
    override func draw(_ dirtyRect:NSRect) {
        let r=bounds.height/2
        Vital.line.setFill();NSBezierPath(roundedRect:bounds,xRadius:r,yRadius:r).fill()
        guard let fraction else {return}
        let width=max(bounds.height,bounds.width*CGFloat(min(1,max(0,fraction))))
        tint.setFill();NSBezierPath(roundedRect:NSRect(x:0,y:0,width:width,height:bounds.height),xRadius:r,yRadius:r).fill()
    }
}

/// Nabız işareti: nabız çizgisi "N" harfini çizer. Uygulama simgesiyle aynı geometri (Icon.swift).
enum NabizMark {
    static let points:[CGPoint]=[.init(x:150,y:560),.init(x:300,y:560),.init(x:370,y:300),.init(x:600,y:720),.init(x:670,y:300),.init(x:740,y:560),.init(x:874,y:560)]
    static func image(size:CGFloat)->NSImage {
        NSImage(size:NSSize(width:size,height:size),flipped:true) { rect in
            guard let c=NSGraphicsContext.current?.cgContext else {return false}
            let s=rect.width/1024;c.scaleBy(x:s,y:s)
            let path=CGMutablePath();path.addLines(between:points)
            c.addPath(path.copy(strokingWithWidth:100,lineCap:.round,lineJoin:.round,miterLimit:10));c.clip()
            let g=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB)!,colors:[Vital.markStart.cgColor,Vital.markEnd.cgColor] as CFArray,locations:[0,1])!
            c.drawLinearGradient(g,start:CGPoint(x:150,y:0),end:CGPoint(x:874,y:0),options:[])
            return true
        }
    }
}

// MARK: Denetimler (fare, klavye ve VoiceOver)

/// Düğme: dolgu zemin, üzerine gelince ve klavye odağında belirginleşir.
final class PillButton: NSButton {
    enum Kind { case normal,quiet,onField,primary }
    private var hovering=false {didSet{needsDisplay=true}}
    private let kind:Kind
    init(title:String?=nil,symbol:String?=nil,tip:String,kind:Kind = .normal,target:AnyObject?,action:Selector) {
        self.kind=kind
        super.init(frame:.zero)
        self.target=target;self.action=action;isBordered=false;wantsLayer=true;translatesAutoresizingMaskIntoConstraints=false
        toolTip=tip;setAccessibilityLabel(title ?? tip);focusRingType = .exterior
        if title != nil {setAccessibilityHelp(tip)}
        if let symbol {setSymbol(symbol,tip:tip);imagePosition=title==nil ? .imageOnly:.imageLeading}
        contentTintColor=foreground;setTitle(title ?? "")
        heightAnchor.constraint(equalToConstant:28).isActive=true
        if title==nil {widthAnchor.constraint(equalToConstant:32).isActive=true}
        setContentCompressionResistancePriority(.required,for:.horizontal)
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeAlways,.inVisibleRect],owner:self))
    }
    required init?(coder:NSCoder){fatalError()}
    private var foreground:NSColor {switch kind {case .onField: return .white; case .quiet: return Vital.dim; case .primary: return Vital.onAccent; case .normal: return Vital.text}}
    func setTitle(_ text:String) {
        guard !text.isEmpty else {title="";return}
        attributedTitle=NSAttributedString(string:text,attributes:[.font:Look.current.font(12,.medium),.foregroundColor:foreground])
        setAccessibilityLabel(text);invalidateIntrinsicContentSize()
    }
    func setSymbol(_ symbol:String,tip:String){image=symbolImage(symbol,12,.semibold);toolTip=tip;if title.isEmpty {setAccessibilityLabel(tip)}}
    override var wantsUpdateLayer:Bool {true}
    override var intrinsicContentSize:NSSize {var s=super.intrinsicContentSize;if !title.isEmpty {s.width+=20};return s}
    private var radius:CGFloat {Look.current == .strip ? 4:Look.current == .color ? 14:7}
    override func updateLayer() {
        layer?.cornerRadius=radius;layer?.cornerCurve = .continuous
        if kind == .primary {layer?.backgroundColor=Vital.cpu.withAlphaComponent(isHighlighted ? 0.8:hovering ? 0.9:1).cgColor;return}
        let base:NSColor=kind == .onField ? .white:Vital.text
        let rest:CGFloat=kind == .quiet ? 0:kind == .onField ? 0.18:0.07
        layer?.backgroundColor=base.withAlphaComponent(isHighlighted ? rest+0.12:hovering ? rest+0.07:rest).cgColor
    }
    override func drawFocusRingMask(){NSBezierPath(roundedRect:bounds,xRadius:radius,yRadius:radius).fill()}
    override var focusRingMaskBounds:NSRect {bounds}
    override func mouseEntered(with event:NSEvent){hovering=true}
    override func mouseExited(with event:NSEvent){hovering=false}
}

/// Aç/kapa anahtarı. Pencere etkin olmasa da durumu okunur.
final class PulseSwitch: NSControl {
    var state:NSControl.StateValue = .off {didSet{needsDisplay=true;setAccessibilityValue(state == .on ? 1:0)}}
    override init(frame:NSRect){super.init(frame:frame);size(width:36,height:21)
        focusRingType = .exterior;setAccessibilityElement(true);setAccessibilityRole(.checkBox);setAccessibilitySubrole(.switch);setAccessibilityValue(0)}
    convenience init(){self.init(frame:.zero)}
    required init?(coder:NSCoder){fatalError()}
    override var intrinsicContentSize:NSSize {NSSize(width:36,height:21)}
    override var acceptsFirstResponder:Bool {true}
    override func draw(_ dirtyRect:NSRect) {
        let on=state == .on,track=bounds.insetBy(dx:0.5,dy:0.5),r=track.height/2
        (on ? Vital.cpu:Vital.faint.withAlphaComponent(0.45)).setFill()
        NSBezierPath(roundedRect:track,xRadius:r,yRadius:r).fill()
        let d=track.height-4,knob=NSRect(x:on ? track.maxX-d-2:track.minX+2,y:track.minY+2,width:d,height:d)
        (on ? Vital.onAccent:NSColor.white).setFill();NSBezierPath(ovalIn:knob).fill()
    }
    override func drawFocusRingMask(){NSBezierPath(roundedRect:bounds,xRadius:bounds.height/2,yRadius:bounds.height/2).fill()}
    override var focusRingMaskBounds:NSRect {bounds}
    private func flip(){state = state == .on ? .off:.on;sendAction(action,to:target)}
    override func mouseDown(with event:NSEvent){flip()}
    override func keyDown(with event:NSEvent){event.charactersIgnoringModifiers==" " ? flip():super.keyDown(with:event)}
    override func accessibilityPerformPress()->Bool{flip();return true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
}

/// Tek seçimli bölümler. Sol/sağ ok değiştirir; VoiceOver her bölümü ayrı seçenek olarak okur.
final class PulseSegments: NSControl {
    let labels:[String]
    var selectedSegment=0 {didSet{needsDisplay=true;setAccessibilityValue(labels.indices.contains(selectedSegment) ? labels[selectedSegment]:"");updateElements()}}
    private let labelFont=Look.current.font(12,.medium)
    private lazy var widths:[CGFloat]=labels.map{ceil(NSAttributedString(string:$0,attributes:[.font:labelFont]).size().width)+20}
    private var elements:[SegmentElement]=[]
    private var radius:CGFloat {Look.current == .strip ? 4:Look.current == .color ? 13:7}
    init(labels:[String]) {
        self.labels=labels;super.init(frame:.zero);translatesAutoresizingMaskIntoConstraints=false
        focusRingType = .exterior;setAccessibilityElement(true);setAccessibilityRole(.radioGroup)
        elements=labels.enumerated().map{index,text in SegmentElement(owner:self,index:index,title:text)}
        setAccessibilityChildren(elements)
        setContentCompressionResistancePriority(.required,for:.horizontal)
        setContentHuggingPriority(.required,for:.horizontal)
    }
    required init?(coder:NSCoder){fatalError()}
    override var intrinsicContentSize:NSSize {NSSize(width:widths.reduce(4,+),height:26)}
    override var acceptsFirstResponder:Bool {true}
    fileprivate func rects()->[NSRect] {var x:CGFloat=2;return widths.map{w in defer{x+=w};return NSRect(x:x,y:2,width:w,height:bounds.height-4)}}
    override func draw(_ dirtyRect:NSRect) {
        Vital.text.withAlphaComponent(0.07).setFill();NSBezierPath(roundedRect:bounds,xRadius:radius,yRadius:radius).fill()
        for (i,r) in rects().enumerated() {
            let selected=i==selectedSegment
            if selected {Vital.cpu.setFill();NSBezierPath(roundedRect:r,xRadius:radius-2,yRadius:radius-2).fill()}
            let s=NSAttributedString(string:labels[i],attributes:[.font:labelFont,.foregroundColor:selected ? Vital.onAccent:Vital.dim]),size=s.size()
            s.draw(at:NSPoint(x:r.midX-size.width/2,y:r.midY-size.height/2))
        }
    }
    override func drawFocusRingMask(){NSBezierPath(roundedRect:bounds,xRadius:radius,yRadius:radius).fill()}
    override var focusRingMaskBounds:NSRect {bounds}
    fileprivate func choose(_ index:Int){guard labels.indices.contains(index),index != selectedSegment else {return};selectedSegment=index;sendAction(action,to:target)}
    override func mouseDown(with event:NSEvent){let p=convert(event.locationInWindow,from:nil);if let i=rects().firstIndex(where:{$0.contains(p)}) {choose(i)}}
    override func keyDown(with event:NSEvent) {
        switch event.specialKey { case .leftArrow: choose(selectedSegment-1); case .rightArrow: choose(selectedSegment+1); default: super.keyDown(with:event) }
    }
    override func layout(){super.layout();updateElements()}
    private func updateElements() {
        for (element,rect) in zip(elements,rects()) {element.setAccessibilityFrameInParentSpace(rect);element.setAccessibilityValue(element.index==selectedSegment ? 1:0)}
    }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
}
private final class SegmentElement: NSAccessibilityElement {
    weak var owner:PulseSegments?
    let index:Int
    init(owner:PulseSegments,index:Int,title:String) {
        self.owner=owner;self.index=index;super.init()
        setAccessibilityRole(.radioButton);setAccessibilityLabel(title);setAccessibilityParent(owner)
    }
    override func accessibilityPerformPress()->Bool{owner?.choose(index);return true}
}

/// Birden çok seçilebilen küçük düğme ("Bellek", "Disk"…): seçiliyken dolu ve onay işaretli.
final class ChipButton: NSButton {
    private let text:String
    init(_ text:String,target:AnyObject?,action:Selector) {
        self.text=text;super.init(frame:.zero)
        self.target=target;self.action=action;title=text;isBordered=false;setButtonType(.pushOnPushOff);translatesAutoresizingMaskIntoConstraints=false
        focusRingType = .exterior;setAccessibilityRole(.checkBox);setAccessibilityLabel(text)
        setContentCompressionResistancePriority(.required,for:.horizontal);setContentHuggingPriority(.required,for:.horizontal)
    }
    required init?(coder:NSCoder){fatalError()}
    override var state:NSControl.StateValue {didSet{needsDisplay=true}}
    private var radius:CGFloat {Look.current == .strip ? 4:Look.current == .color ? 13:7}
    private var line:NSAttributedString {NSAttributedString(string:text,attributes:[.font:Look.current.font(12,.medium),.foregroundColor:state == .on ? Vital.onAccent:Vital.dim])}
    override var intrinsicContentSize:NSSize {NSSize(width:ceil(line.size().width)+32,height:26)}
    override func draw(_ dirtyRect:NSRect) {
        let shape=NSBezierPath(roundedRect:bounds.insetBy(dx:0.5,dy:0.5),xRadius:radius,yRadius:radius),on=state == .on
        if on {Vital.cpu.setFill();shape.fill()} else {Vital.faint.withAlphaComponent(0.55).setStroke();shape.lineWidth=1;shape.stroke()}
        let tint=on ? Vital.onAccent:Vital.faint
        if let mark=symbolImage(on ? "checkmark":"plus",9,.bold)?.withSymbolConfiguration(.init(paletteColors:[tint]).applying(.init(pointSize:9,weight:.bold))) {
            mark.draw(in:NSRect(x:9,y:(bounds.height-mark.size.height)/2,width:mark.size.width,height:mark.size.height),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        }
        let size=line.size();line.draw(at:NSPoint(x:23,y:(bounds.height-size.height)/2))
    }
    override func drawFocusRingMask(){NSBezierPath(roundedRect:bounds,xRadius:radius,yRadius:radius).fill()}
    override var focusRingMaskBounds:NSRect {bounds}
}
