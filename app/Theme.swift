import AppKit

// Nabız'ın görünümü: sistemle bütün, satır satır liste. Renk, yazı ve ortak denetimler burada.

enum Style {
    static let inset:CGFloat=16,cardRadius:CGFloat=10,controlRadius:CGFloat=7
    static func font(_ size:CGFloat,_ weight:NSFont.Weight = .regular)->NSFont {.systemFont(ofSize:size,weight:weight)}
    /// Değişen rakamlar satırı oynatmasın diye eşit genişlikte.
    static func digits(_ size:CGFloat,_ weight:NSFont.Weight = .medium)->NSFont {.monospacedDigitSystemFont(ofSize:size,weight:weight)}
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

enum Palette {
    static let background=Tone(0xF3F3F5,0x1E1F21),surface=Tone(0xFFFFFF,0x2A2B2E),line=Tone(0xE1E1E6,0x3B3C40)
    static let text=Tone(0x1B1C1E,0xF3F3F5),dim=Tone(0x54555B,0xBDBEC4),faint=Tone(0x64656C,0xA0A1A9)
    /// Seçili denetim ve sakin durum; `onAccent` üstündeki yazı.
    static let accent=Tone(0x0B7455,0x46D39A),onAccent=Tone(0xFFFFFF,0x06251A)
    static let busy=Tone(0x8F5200,0xFFB648),attention=Tone(0xBF2F20,0xFF8375)
    static let down=Tone(0x1D5FB4,0x74B4FF),up=Tone(0xA8480F,0xFFA06B)
}

/// Görünümlerin kullandığı renkler; açık ve koyu görünümü kendiliğinden izler.
enum Vital {
    static let background=Palette.background.color,surface=Palette.surface.color,line=Palette.line.color
    static let text=Palette.text.color,dim=Palette.dim.color,faint=Palette.faint.color
    static let cpu=Palette.accent.color,onAccent=Palette.onAccent.color
    static let heat=Palette.busy.color,alert=Palette.attention.color
    static let down=Palette.down.color,up=Palette.up.color
    /// Uygulama simgesiyle aynı işaret renkleri.
    static let markStart=Tone.rgb(0x1FB980),markEnd=Tone.rgb(0x2E9BE6)
    static func status(_ severity:Severity)->NSColor {switch severity {case .calm: return cpu; case .busy: return heat; case .attention: return alert}}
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
    init(){super.init(Vital.surface,radius:Style.cardRadius);translatesAutoresizingMaskIntoConstraints=false}
    required init?(coder:NSCoder){fatalError()}
}
func hairline(width:CGFloat?=nil)->NSView { FillView(Vital.line).size(width:width,height:1) }

/// Bölüm başlığı: normal yazım, büyük harf dizisi yok.
func caption(_ text:String,color:NSColor=Vital.dim)->NSTextField { label(text,Style.font(12,.semibold),color) }

/// İndirme ve gönderme izi: `down` eksenin üstünde, `up` altında. En yüksek değere göre ölçeklenir.
final class TraceView: NSView {
    var down:[Double]=[] {didSet{needsDisplay=true}}
    var up:[Double]=[] {didSet{needsDisplay=true}}
    /// Çok küçük trafik grafiği doldurmasın (bayt/sn).
    private let floorValue:Double=8_000
    override func draw(_ dirtyRect:NSRect) {
        let rect=bounds.insetBy(dx:0,dy:2)
        Vital.line.setFill();NSRect(x:rect.minX,y:rect.midY-0.5,width:rect.width,height:1).fill()
        plot(down,in:NSRect(x:rect.minX,y:rect.midY+1,width:rect.width,height:rect.height/2-1),color:Vital.down,flip:false)
        plot(up,in:NSRect(x:rect.minX,y:rect.minY,width:rect.width,height:rect.height/2-1),color:Vital.up,flip:true)
    }
    private func plot(_ data:[Double],in rect:NSRect,color:NSColor,flip:Bool) {
        guard data.count>1 else {return}
        let top=max(floorValue,(data.max() ?? 0)*1.15)
        let step=rect.width/CGFloat(Series.capacity-1),start=rect.maxX-step*CGFloat(data.count-1)
        func point(_ i:Int)->NSPoint {
            let f=CGFloat(min(1,max(0,data[i]/top)))
            return NSPoint(x:start+step*CGFloat(i),y:flip ? rect.maxY-rect.height*f:rect.minY+rect.height*f)
        }
        let line=NSBezierPath();line.move(to:point(0))
        for i in 1..<data.count {line.line(to:point(i))}
        let area=line.copy() as! NSBezierPath,base=flip ? rect.maxY:rect.minY
        area.line(to:NSPoint(x:rect.maxX,y:base));area.line(to:NSPoint(x:start,y:base));area.close()
        color.withAlphaComponent(0.12).setFill();area.fill()
        color.setStroke();line.lineWidth=1.5;line.lineCapStyle = .round;line.lineJoinStyle = .round;line.stroke()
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
    enum Kind { case normal,quiet,primary }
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
    private var foreground:NSColor {switch kind {case .quiet: return Vital.dim; case .primary: return Vital.onAccent; case .normal: return Vital.text}}
    func setTitle(_ text:String) {
        guard !text.isEmpty else {title="";return}
        attributedTitle=NSAttributedString(string:text,attributes:[.font:Style.font(12,.medium),.foregroundColor:foreground])
        setAccessibilityLabel(text);invalidateIntrinsicContentSize()
    }
    func setSymbol(_ symbol:String,tip:String){image=symbolImage(symbol,12,.semibold);toolTip=tip;if title.isEmpty {setAccessibilityLabel(tip)}}
    override var wantsUpdateLayer:Bool {true}
    override var intrinsicContentSize:NSSize {var s=super.intrinsicContentSize;if !title.isEmpty {s.width+=20};return s}
    private let radius=Style.controlRadius
    override func updateLayer() {
        layer?.cornerRadius=radius;layer?.cornerCurve = .continuous
        if kind == .primary {layer?.backgroundColor=Vital.cpu.withAlphaComponent(isHighlighted ? 0.8:hovering ? 0.9:1).cgColor;return}
        let rest:CGFloat=kind == .quiet ? 0:0.07
        layer?.backgroundColor=Vital.text.withAlphaComponent(isHighlighted ? rest+0.12:hovering ? rest+0.07:rest).cgColor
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
    private let labelFont=Style.font(12,.medium)
    private lazy var widths:[CGFloat]=labels.map{ceil(NSAttributedString(string:$0,attributes:[.font:labelFont]).size().width)+20}
    private var elements:[SegmentElement]=[]
    private let radius=Style.controlRadius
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
    private let radius=Style.controlRadius
    private var line:NSAttributedString {NSAttributedString(string:text,attributes:[.font:Style.font(12,.medium),.foregroundColor:state == .on ? Vital.onAccent:Vital.dim])}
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
