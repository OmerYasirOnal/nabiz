import AppKit

// Menü çubuğu öğeleri. Sistem: Nabız çizgisi, Mac çalıştıkça soldan sağa dolar; istenirse rakamlar da eklenir.
// Ağ: o an hangi yön yüksekse onun hızı, renkli okuyla; istenirse iki yön iki satırda. İkisi de her yeni ölçümde bir kez atar, arada durur (pil).
// Genişlik en geniş olası değere göre bir kez hesaplanır; rakamlar değişince öğe kaymaz.
final class MenuMeter: NSView {
    enum Section { case metric, network }
    /// Sistem öğesinin bir parçası. `value` yüzdedir; durum çizgisinde işlemci yüküdür.
    struct Item:Equatable {
        var kind:MenuItem
        var value:Double?
        var alert=false
        var symbol:String? {switch kind {case .status: return nil; case .cpu: return Metric.cpu.symbol; case .memory: return Metric.memory.symbol; case .gpu: return Metric.gpu.symbol}}
    }
    var section:Section = .metric
    var items:[Item]=[Item(kind:.cpu)] {didSet{if oldValue != items {from=oldValue.first{$0.kind == .status}?.value;needsDisplay=true}}}
    var traffic=noValue {didSet{if oldValue != traffic {needsDisplay=true}}}
    var paused=false {didSet{if oldValue != paused {needsDisplay=true}}}
    /// Atışın ilerlemesi 0...1; nil iken öğe durgundur.
    private var progress:Double?,from:Double?,beatTimer:Timer?
    /// Yeni ölçüm geldi: bir kez at. Hareketi azalt, düşük güç kipi ya da görünmeyen öğe: atma.
    func beat() {
        guard !paused,progress==nil,let window,window.occlusionState.contains(.visible),
              section == .metric ? items.contains(where:{$0.kind == .status}):hasTraffic,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,!ProcessInfo.processInfo.isLowPowerModeEnabled else {return}
        let start=ProcessInfo.processInfo.systemUptime,load=items.first{$0.kind == .status}?.value ?? 0
        let duration=section == .network ? 0.8:1.0-0.45*min(100,max(0,load))/100 // Yük arttıkça hızlanır.
        progress=0
        let timer=Timer(timeInterval:1/30,repeats:true) { [weak self] timer in
            guard let self else {timer.invalidate();return}
            let p=(ProcessInfo.processInfo.systemUptime-start)/duration
            self.progress=p<1 ? p:nil;self.needsDisplay=true
            if p>=1 {timer.invalidate();self.beatTimer=nil}
        }
        beatTimer=timer;RunLoop.main.add(timer,forMode:.common)
    }
    override func viewDidMoveToWindow(){super.viewDidMoveToWindow();if window==nil {beatTimer?.invalidate();beatTimer=nil;progress=nil}}
    private var hasTraffic:Bool {traffic.contains{("1"..."9").contains($0)}}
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
    private static let networkWidth=max(width("999",valueFont),unitArrow+width("MB/s",unitFont))+2
    private static let arrowWidth:CGFloat=10,unitArrow:CGFloat=7
    private static let pairWidth=arrowWidth+max(width("999K",pairFont),width("9.9M",pairFont))+1
    private static let gap:CGFloat=7,symbolWidth:CGFloat=14,statusWidth:CGFloat=22
    private func width(_ item:Item)->CGFloat {item.kind == .status ? Self.statusWidth:Self.metricWidth+(labelled ? Self.symbolWidth:0)}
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
                item.kind == .status ? drawPulse(item,in:slot):drawValue(item,in:slot)
                x+=slot.width+Self.gap
            }
            return
        }
        let valueColor=paused ? secondary:foreground
        let lines=traffic.split(separator:"\n").map(String.init)
        if lines.count==2 {
            for (i,line) in lines.enumerated() {
                let baseline=offset+(i==0 ? 12.5:2),amount=String(line.dropFirst(2))
                let text=NSAttributedString(string:amount,attributes:[.font:Self.pairFont,.foregroundColor:valueColor])
                text.draw(at:NSPoint(x:bounds.midX+preferredWidth/2-0.5-text.size().width,y:baseline+Self.pairFont.descender))
                drawArrow(down:line.hasPrefix("↓"),active:!paused && amount.contains{("1"..."9").contains($0)},x:bounds.midX-preferredWidth/2+3.5,midY:baseline+3.4)
            }
            return
        }
        let parts=traffic.split(separator:" ",maxSplits:1).map(String.init)
        let direction=parts.count==2 ? parts[0]:""
        let amount=parts.count==2 ? parts[1]:traffic
        let unitStart=amount.firstIndex(where:{$0.isLetter}) ?? amount.endIndex
        let number=String(amount[..<unitStart]),unit=String(amount[unitStart...])
        centered(number,font:Self.valueFont,color:valueColor,baseline:offset+9.5)
        guard !direction.isEmpty else {return}
        let label=NSAttributedString(string:unit,attributes:[.font:Self.unitFont,.foregroundColor:secondary])
        let left=(bounds.width-Self.unitArrow-label.size().width)/2
        label.draw(at:NSPoint(x:left+Self.unitArrow,y:offset+1.25+Self.unitFont.descender))
        drawArrow(down:direction=="↓",active:!paused && hasTraffic,x:left+2.5,midY:offset+4,half:2.6)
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
        (item.alert ? NSColor.systemOrange:Vital.cpu).setFill();NSBezierPath(roundedRect:fill,xRadius:1.25,yRadius:1.25).fill()
    }
    /// Renkli yön oku; veri akarken atışta yönüne doğru kayar, boşta soluktur.
    private func drawArrow(down:Bool,active:Bool,x:CGFloat,midY:CGFloat,half:CGFloat=3) {
        let sign:CGFloat=down ? -1:1,shift=active ? sign*CGFloat(sin(.pi*(progress ?? 0)))*0.7:0
        let tip=NSPoint(x:x,y:midY+sign*half+shift),path=NSBezierPath()
        path.move(to:NSPoint(x:x,y:midY-sign*half+shift));path.line(to:tip)
        path.move(to:NSPoint(x:x-2.2,y:tip.y-sign*2.2));path.line(to:tip);path.line(to:NSPoint(x:x+2.2,y:tip.y-sign*2.2))
        path.lineWidth=1.5;path.lineCapStyle = .round;path.lineJoinStyle = .round
        (down ? Vital.down:Vital.up).withAlphaComponent(active ? 1:0.45).setStroke();path.stroke()
    }
    /// Durum: Nabız çizgisi. Dolu kısım işlemci yüküdür. Dikkat gerekince turuncu olur ve köşesine nokta gelir (yalnız renge bağlı değil).
    private func drawPulse(_ item:Item,in slot:NSRect) {
        let marks=NabizMark.points,scale=(slot.width-2)/(marks[marks.count-1].x-marks[0].x)
        let swell=1+0.3*CGFloat(sin(.pi*(progress ?? 0)))
        let line=marks.map{NSPoint(x:slot.minX+1+($0.x-marks[0].x)*scale,y:slot.minY+11+(512-$0.y)*scale*swell)}
        let color:NSColor=item.alert ? .systemOrange:Vital.cpu
        func stroke(_ points:[NSPoint],_ color:NSColor) {
            let path=NSBezierPath();for (i,p) in points.enumerated() {i==0 ? path.move(to:p):path.line(to:p)}
            path.lineWidth=1.9;path.lineCapStyle = .round;path.lineJoinStyle = .round;color.setStroke();path.stroke()
        }
        stroke(line,NSColor.labelColor.withAlphaComponent(0.3))
        if let value=item.value {
            let ease=progress.map{min(1,$0*2)} ?? 1,shown=(from ?? value)+(value-(from ?? value))*ease
            stroke(Self.cut(line,CGFloat(min(100,max(4,shown)))/100),color)
        }
        if let progress { // Çizgi boyunca geçen parlak nokta.
            let p=Self.cut(line,CGFloat(progress)).last ?? line[0],r=1.9*CGFloat(sin(.pi*progress))
            NSColor.labelColor.setFill();NSBezierPath(ovalIn:NSRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r)).fill()
        }
        if item.alert {color.setFill();NSBezierPath(ovalIn:NSRect(x:slot.maxX-4.5,y:slot.minY+16.5,width:4.5,height:4.5)).fill()}
    }
    /// Kırık çizginin baştan `part` (0...1) kadarı.
    static func cut(_ points:[NSPoint],_ part:CGFloat)->[NSPoint] {
        let lengths=zip(points,points.dropFirst()).map{hypot($1.x-$0.x,$1.y-$0.y)}
        var left=lengths.reduce(0,+)*min(1,max(0,part)),result=[points[0]]
        for (i,length) in lengths.enumerated() {
            let a=points[i],b=points[i+1]
            if left<length {let t=left/length;result.append(NSPoint(x:a.x+(b.x-a.x)*t,y:a.y+(b.y-a.y)*t));break}
            result.append(b);left-=length
        }
        return result
    }
    private func drawPause(color:NSColor,offset:CGFloat) {
        color.setFill()
        let mid=bounds.width/2
        for x in [mid-3.5,mid+1] {NSBezierPath(roundedRect:NSRect(x:x,y:offset+6,width:2.5,height:10),xRadius:1.25,yRadius:1.25).fill()}
    }
}
