import AppKit

// Menü çubuğu öğeleri: seçilen ölçüler yan yana; büyük, yuvarlak rakam ve altında ince bir gösterge.
// Genişlik en geniş olası değere göre bir kez hesaplanır; rakamlar değişince öğe kaymaz.
final class MenuMeter: NSView {
    enum Section { case metric, network }
    /// Sistem öğesinin bir parçası. `value` yüzdedir; durum simgesinde boştur.
    struct Item:Equatable {
        var kind:MenuItem
        var value:Double?
        var alert=false
        var symbol:String? {switch kind {case .status: return nil; case .cpu: return Metric.cpu.symbol; case .memory: return Metric.memory.symbol; case .gpu: return Metric.gpu.symbol}}
    }
    var section:Section = .metric
    var items:[Item]=[Item(kind:.cpu)] {didSet{if oldValue != items {needsDisplay=true}}}
    var traffic=noValue {didSet{if oldValue != traffic {needsDisplay=true}}}
    var paused=false {didSet{if oldValue != paused {needsDisplay=true}}}
    /// Herhangi bir parça dikkat istiyorsa.
    var alert:Bool {items.contains{$0.alert}}
    /// Birden çok rakam yan yanaysa hangisinin ne olduğu simgeyle ayrılır.
    private var labelled:Bool {items.filter{$0.kind != .status}.count>1}

    private static func rounded(_ size:CGFloat,_ weight:NSFont.Weight)->NSFont {
        let base=NSFont.monospacedDigitSystemFont(ofSize:size,weight:weight)
        return base.fontDescriptor.withDesign(.rounded).flatMap{NSFont(descriptor:$0,size:size)} ?? base
    }
    private static let valueFont=rounded(12,.semibold)
    private static let percentFont=rounded(8.5,.semibold)
    private static let unitFont=NSFont.systemFont(ofSize:7.5,weight:.semibold)
    private static let pairFont=rounded(9.5,.semibold)
    private static func width(_ s:String,_ f:NSFont)->CGFloat {ceil(NSAttributedString(string:s,attributes:[.font:f]).size().width)}
    private static let metricWidth=width("100",valueFont)+width("%",percentFont)+3
    private static let networkWidth=max(width("99.9",valueFont),width("↓ MB/s",unitFont))+4
    private static let pairWidth=width("↓ 99.9M",pairFont)+4
    private static let gap:CGFloat=7,symbolWidth:CGFloat=14
    private func width(_ item:Item)->CGFloat {item.kind == .status ? 16:Self.metricWidth+(labelled ? Self.symbolWidth:0)}
    var preferredWidth:CGFloat {
        if section == .network {return traffic.contains("\n") ? Self.pairWidth:Self.networkWidth}
        return paused ? 16:items.reduce(0){$0+width($1)}+Self.gap*CGFloat(max(0,items.count-1))
    }
    override var intrinsicContentSize:NSSize {NSSize(width:preferredWidth,height:22)}

    override func hitTest(_ point:NSPoint)->NSView? { nil }
    override func viewDidChangeEffectiveAppearance() { needsDisplay=true }

    override func draw(_ dirtyRect:NSRect) {
        let foreground=NSColor.labelColor
        let secondary=foreground.withAlphaComponent(0.6)
        let offset=(bounds.height-22)/2
        if section == .metric {
            if paused { drawPause(color:secondary,offset:offset); return }
            var x=(bounds.width-preferredWidth)/2
            for item in items {
                let slot=NSRect(x:x,y:offset,width:width(item),height:22)
                item.kind == .status ? drawPulse(in:slot,alert:item.alert):drawValue(item,in:slot)
                x+=slot.width+Self.gap
            }
            return
        }
        let valueColor=paused ? secondary:foreground
        let lines=traffic.split(separator:"\n").map(String.init)
        if lines.count==2 {
            centered(lines[0],font:Self.pairFont,color:valueColor,baseline:offset+12.5)
            centered(lines[1],font:Self.pairFont,color:valueColor,baseline:offset+2)
            return
        }
        let parts=traffic.split(separator:" ",maxSplits:1).map(String.init)
        let direction=parts.count==2 ? parts[0]:""
        let amount=parts.count==2 ? parts[1]:traffic
        let unitStart=amount.firstIndex(where:{$0.isLetter}) ?? amount.endIndex
        let number=String(amount[..<unitStart]),unit=String(amount[unitStart...])
        centered(number,font:Self.valueFont,color:valueColor,baseline:offset+9.5)
        centered([direction,unit].filter{!$0.isEmpty}.joined(separator:" "),font:Self.unitFont,color:secondary,baseline:offset+1.25)
    }

    private func centered(_ value:String,font:NSFont,color:NSColor,baseline:CGFloat) {
        let line=NSAttributedString(string:value,attributes:[.font:font,.foregroundColor:color])
        line.draw(at:NSPoint(x:(bounds.width-line.size().width)/2,y:baseline+font.descender))
    }
    /// Rakam, küçük yüzde işareti ve altında ince gösterge.
    private func drawValue(_ item:Item,in slot:NSRect) {
        let tint:NSColor=item.alert ? .systemOrange:.labelColor
        var area=slot
        if labelled,let name=item.symbol,let image=symbolImage(name,9.5,.semibold)?.withSymbolConfiguration(.init(paletteColors:[tint.withAlphaComponent(0.8)]).applying(.init(pointSize:9.5,weight:.semibold))) {
            image.draw(in:NSRect(x:slot.minX,y:slot.minY+(22-image.size.height)/2,width:image.size.width,height:image.size.height))
            area.origin.x+=Self.symbolWidth;area.size.width-=Self.symbolWidth
        }
        let number=NSAttributedString(string:item.value.map{String(format:"%.0f",$0)} ?? noValue,attributes:[.font:Self.valueFont,.foregroundColor:tint])
        let sign=NSAttributedString(string:"%",attributes:[.font:Self.percentFont,.foregroundColor:tint.withAlphaComponent(0.75)])
        // Türkçede yüzde işareti rakamın önündedir.
        let line=NSMutableAttributedString()
        if item.value != nil && appIsTurkish {line.append(sign)}
        line.append(number)
        if item.value != nil && !appIsTurkish {line.append(sign)}
        line.draw(at:NSPoint(x:area.midX-line.size().width/2,y:slot.minY+8.5+Self.valueFont.descender))
        let track=NSRect(x:area.minX+3,y:slot.minY+2.5,width:area.width-6,height:2.5)
        NSColor.labelColor.withAlphaComponent(0.18).setFill();NSBezierPath(roundedRect:track,xRadius:1.25,yRadius:1.25).fill()
        guard let value=item.value else {return}
        var fill=track;fill.size.width=max(track.height,track.width*CGFloat(min(100,max(0,value)))/100)
        tint.setFill();NSBezierPath(roundedRect:fill,xRadius:1.25,yRadius:1.25).fill()
    }
    /// Durum simgesi: Nabız çizgisi. Dikkat gerekince turuncu olur ve köşesine nokta gelir (yalnız renge bağlı değil).
    private func drawPulse(in slot:NSRect,alert:Bool) {
        let path=NSBezierPath(),s=slot.width/1024*0.98,x0=slot.minX+(slot.width-1024*s)/2
        for (i,p) in NabizMark.points.enumerated() {
            let point=NSPoint(x:x0+p.x*s,y:slot.minY+11+(512-p.y)*s)
            i==0 ? path.move(to:point):path.line(to:point)
        }
        path.lineWidth=1.6;path.lineCapStyle = .round;path.lineJoinStyle = .round
        let color:NSColor=alert ? .systemOrange:.labelColor
        color.setStroke();path.stroke()
        if alert {color.setFill();NSBezierPath(ovalIn:NSRect(x:slot.maxX-4.5,y:slot.minY+15.5,width:4.5,height:4.5)).fill()}
    }
    private func drawPause(color:NSColor,offset:CGFloat) {
        color.setFill()
        let mid=bounds.width/2
        for x in [mid-3.5,mid+1] {NSBezierPath(roundedRect:NSRect(x:x,y:offset+6,width:2.5,height:10),xRadius:1.25,yRadius:1.25).fill()}
    }
}
