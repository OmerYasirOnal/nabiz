import Foundation

// "Mac'im iyi mi, değilse neden ve ne yapabilirim": ölçümleri düz dile çeviren saf mantık.
// Burada ölçüm ya da arayüz yoktur; HealthTests.swift aynı işlevleri sabit değerlerle dener.

enum Severity:Int,Comparable {
    case calm=0,busy,attention
    static func <(a:Severity,b:Severity)->Bool {a.rawValue<b.rawValue}
}
enum HealthAction { case activityMonitor,storage }

/// Panelin tepesindeki cevap: durum, nedeni ve yapılabilecek şey.
struct Verdict {
    var severity:Severity
    var headline:String
    var detail:String
    var action:HealthAction?
}

/// Kullanıcının panelde açıp kapatabildiği ölçüler. Ham değerler kalıcı ayar anahtarıdır; değiştirilmez.
enum Metric:String,CaseIterable {
    case cpu,memory,gpu,heat,disk
    var title:String {
        switch self {
        case .cpu: return L("İşlemci","Processor")
        case .memory: return L("Bellek","Memory")
        case .gpu: return L("Grafik","Graphics")
        case .heat: return L("Isı","Heat")
        case .disk: return L("Disk","Storage")
        }
    }
    var symbol:String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .gpu: return "display"
        case .heat: return "thermometer.medium"
        case .disk: return "internaldrive"
        }
    }
    /// Üzerine gelince ve VoiceOver yardımında: bu ölçü ne işe yarar.
    var explanation:String {
        switch self {
        case .cpu: return L("Mac'inizin işlem gücünün ne kadarı kullanılıyor. Kısa süreli yükselmeler normaldir.","How much of your Mac's computing power is in use. Short spikes are normal.")
        case .memory: return L("Açık uygulamaların kullandığı bellek. Yüzdenin yüksek olması tek başına sorun değildir; macOS'un zorlanıp zorlanmadığına bakılır.","Memory used by open apps. A high percentage alone isn't a problem; what matters is whether macOS is struggling.")
        case .gpu: return L("Ekran, video ve oyunlar için kullanılan grafik gücü.","Graphics power used for display, video and games.")
        case .heat: return L("Mac'inizin ısısı. Isındığında macOS hızı düşürebilir.","How warm your Mac is. macOS may slow down when it gets hot.")
        case .disk: return L("Ana diskinizde kullanılabilir alan. Dakikada bir yenilenir.","Space available on your main disk. Refreshed every minute.")
        }
    }
}

/// Tek ölçünün gösterime hazır hâli; üç yerleşim de aynı bilgiyi çizer.
struct Reading {
    var metric:Metric
    var value:String
    /// Rakamın düz dildeki karşılığı.
    var word:String
    var fraction:Double?
    var severity:Severity
    var trace:[Double]
}

enum Health {
    static let lowDisk=10.0*1_000_000_000
    static let criticalDisk=3.0*1_000_000_000

    /// Anlık sıçrama değil süren yük: son ~15 saniyenin ortalaması. Yeterli ölçüm yoksa nil.
    static func sustained(_ values:[Double],interval:Int)->Double? {
        let count=max(3,Int((15.0/Double(max(1,interval))).rounded(.up)))
        guard values.count>=count else {return nil}
        return values.suffix(count).reduce(0,+)/Double(count)
    }

    /// Süreç yükü çekirdek başına ölçülür (%100'ü aşabilir); panelde bütün Mac'e oranı gösterilir.
    static func share(_ perCore:Double,cores:Int=ProcessInfo.processInfo.activeProcessorCount)->Double {
        min(100,max(0,perCore/Double(max(1,cores))))
    }

    /// Yardımcı süreç adlarını kullanıcının tanıdığı uygulamaya çevirir ve aynı uygulamayı birleştirir.
    static func friendly(_ apps:[AppLoad])->[AppLoad] {
        var order:[String]=[],loads:[String:Double]=[:]
        for app in apps {
            let name=friendlyName(app.name)
            if loads[name]==nil {order.append(name)}
            loads[name,default:0]+=app.cpu
        }
        return order.map{AppLoad(name:$0,cpu:loads[$0]!)}.sorted{$0.cpu>$1.cpu}
    }
    static func friendlyName(_ name:String)->String {
        if name.hasPrefix("com.apple.WebKit") {return L("Web sayfaları (Safari)","Web pages (Safari)")}
        if let range=name.range(of:" Helper"),range.lowerBound>name.startIndex {return String(name[..<range.lowerBound])}
        return name
    }

    /// Öncelik kullanıcıyı en çok etkileyenden başlar: ısı, bellek, disk, süren işlemci yükü.
    static func evaluate(_ s:Snapshot,sustainedCPU:Double?,apps:[AppLoad],thermal:Int,threshold:Int,cores:Int=ProcessInfo.processInfo.activeProcessorCount)->Verdict {
        let top=apps.first.flatMap{share($0.cpu,cores:cores)>=10 ? $0:nil}
        var found:[(Verdict,String)]=[]
        func add(_ severity:Severity,_ headline:String,_ detail:String,_ action:HealthAction,also:String) {
            found.append((Verdict(severity:severity,headline:headline,detail:detail,action:action),also))
        }
        if thermal>=2 {
            let close=top.map{L("\($0.name) şu an en çok çalışan uygulama; işiniz bittiyse kapatın.","\($0.name) is working hardest right now; quit it if you're done.")} ?? L("Ağır uygulamaları kapatın, havalandırmayı açık bırakın.","Quit heavy apps and keep the vents clear.")
            add(.attention,thermal>=3 ? L("Mac'iniz çok ısındı","Your Mac is very hot"):L("Mac'iniz ısındı","Your Mac is running hot"),L("Soğuyana kadar yavaşlayabilir. ","It may slow down until it cools. ")+close,.activityMonitor,also:L("Mac'iniz de ısındı.","Your Mac is also hot."))
        }
        if s.pressure>=2 {
            let full=s.pressure>=4
            add(.attention,full ? L("Bellek neredeyse doldu","Memory is almost full"):L("Bellek azalıyor","Memory is running low"),
                full ? L("Mac'iniz yavaşlayabilir. Kullanmadığınız uygulamaları ve tarayıcı sekmelerini kapatın.","Your Mac may slow down. Close apps and browser tabs you aren't using."):L("Yavaşlık hissederseniz kullanmadığınız uygulamaları ve sekmeleri kapatın.","If things feel slow, close apps and tabs you aren't using."),
                .activityMonitor,also:L("Bellek de azalıyor.","Memory is also running low."))
        }
        if let free=s.diskFree,free<lowDisk {
            let space=diskText(free)
            add(.attention,free<criticalDisk ? L("Disk neredeyse doldu","Storage is almost full"):L("Disk alanı azaldı","Storage is running low"),
                L("\(space) boş yer kaldı. Çöp Sepeti'ni boşaltın ya da büyük dosyaları silin.","\(space) left. Empty the Trash or remove large files."),.storage,also:L("Disk alanı da azaldı.","Storage is also running low."))
        }
        if let load=sustainedCPU,load>=Double(threshold) {
            let why=top.map{L("En çok \($0.name) çalışıyor. Beklediğiniz bir iş değilse uygulamayı kapatıp yeniden açın.","\($0.name) is doing the most work. If you don't expect it, quit and reopen the app.")} ?? L("Ağır bir iş sürüyor. Yavaşlık hissederseniz kullanmadığınız uygulamaları kapatın.","Something heavy is running. If things feel slow, quit apps you aren't using.")
            add(.busy,L("Mac'iniz yoğun çalışıyor","Your Mac is working hard"),why,.activityMonitor,also:L("İşlemci de yoğun.","The processor is also busy."))
        }
        guard var (first,_)=found.first else {
            guard s.cpu != nil || s.memoryValid else {return Verdict(severity:.calm,headline:L("Ölçüm bekleniyor","Waiting for a reading"),detail:L("İlk değerler birkaç saniye içinde gelir.","The first values arrive in a few seconds."))}
            return Verdict(severity:.calm,headline:L("Mac'iniz iyi durumda","Your Mac is doing fine"),detail:calmDetail(s,thermal:thermal))
        }
        if found.count>1 {first.detail+=" "+found[1].1}
        return first
    }
    /// Yalnız gerçekten okunabilen ölçüler için güvence verir.
    private static func calmDetail(_ s:Snapshot,thermal:Int)->String {
        var parts:[String]=[]
        if s.pressure==1 {parts.append(L("bellek yeterli","memory is fine"))}
        if thermal<=1 {parts.append(thermal==0 ? L("ısı normal","heat is normal"):L("biraz ılık ama sorun yok","a little warm, nothing to worry about"))}
        if s.diskFree != nil {parts.append(L("diskte yer var","there's room on disk"))}
        guard let first=parts.first else {return L("Dikkat gerektiren bir şey yok.","Nothing needs your attention.")}
        let text=([first.prefix(1).uppercased(with:appLocale)+first.dropFirst()]+parts.dropFirst()).joined(separator:", ")
        return text+"."
    }

    static func loadWord(_ value:Double?)->String {
        guard let value else {return L("okunamıyor","unavailable")}
        return value<50 ? L("rahat","light"):value<80 ? L("çalışıyor","working"):L("yoğun","busy")
    }
    static func reading(_ metric:Metric,_ s:Snapshot,traces:Traces,thermal:Int,threshold:Int,interval:Int)->Reading {
        switch metric {
        case .cpu:
            let hot=(sustained(traces.cpu.values,interval:interval) ?? 0)>=Double(threshold)
            return Reading(metric:metric,value:pct(s.cpu),word:loadWord(s.cpu),fraction:s.cpu.map{$0/100},severity:hot ? .busy:.calm,trace:traces.cpu.values)
        case .memory:
            guard s.memoryValid,s.ramTotal>0 else {return Reading(metric:metric,value:"—",word:loadWord(nil),fraction:nil,severity:.calm,trace:[])}
            let used=s.ramUsed/s.ramTotal
            let word=s.pressure>=4 ? L("neredeyse dolu","almost full"):s.pressure>=2 ? L("azalıyor","running low"):s.pressure==1 ? L("yeterli","enough"):L("\(memoryText(s.ramUsed)) kullanımda","\(memoryText(s.ramUsed)) in use")
            return Reading(metric:metric,value:pct(used*100),word:word,fraction:used,severity:s.pressure>=2 ? .attention:.calm,trace:traces.memory.values)
        case .gpu:
            return Reading(metric:metric,value:pct(s.gpu),word:loadWord(s.gpu),fraction:s.gpu.map{$0/100},severity:.calm,trace:traces.gpu.values)
        case .heat:
            let word=[L("normal","normal"),L("ılık","warm"),L("sıcak","hot"),L("çok sıcak","very hot")][min(3,max(0,thermal))]
            let severity:Severity=thermal>=2 ? .attention:.calm
            if s.sensors,let t=s.temperature {return Reading(metric:metric,value:String(format:"%.0f°",t),word:word,fraction:min(1,t/105),severity:severity,trace:traces.heat.values)}
            return Reading(metric:metric,value:word.prefix(1).uppercased(with:appLocale)+word.dropFirst(),word:L("macOS'a göre","per macOS"),fraction:Double(min(3,max(0,thermal))+1)/4,severity:severity,trace:traces.heat.values)
        case .disk:
            guard let free=s.diskFree else {return Reading(metric:metric,value:"—",word:loadWord(nil),fraction:nil,severity:.calm,trace:[])}
            let used=s.diskTotal.flatMap{$0>0 ? min(1,max(0,1-free/$0)):nil}
            return Reading(metric:metric,value:diskText(free),word:L("boş yer","free"),fraction:used,severity:free<lowDisk ? .attention:.calm,trace:[])
        }
    }

    /// Ağ panelinin cümlesi. Nabız bağlantının çalışıp çalışmadığını ölçmez; yalnız akan veriyi söyler.
    static func network(down:Double?,up:Double?)->(String,String) {
        guard let down,let up else {return (L("Ölçüm bekleniyor","Waiting for a reading"),L("İlk değerler birkaç saniye içinde gelir.","The first values arrive in a few seconds."))}
        let busiest=max(down,up)
        guard busiest>=50_000 else {return (L("İnternet kullanımı düşük","Little internet use"),L("Şu an önemli bir indirme ya da gönderme yok.","No significant download or upload right now."))}
        let title=down>=up ? L("İndirme sürüyor","Downloading"):L("Gönderme sürüyor","Uploading")
        return (title,gigabyteEstimate(busiest))
    }
    static func gigabyteEstimate(_ rate:Double)->String {
        let seconds=1_000_000_000/max(1,rate)
        if seconds<60 {return L("Bu hızla 1 GB bir dakikadan kısa sürer.","At this speed 1 GB takes under a minute.")}
        let minutes=Int((seconds/60).rounded())
        if minutes<90 {return L("Bu hızla 1 GB yaklaşık \(minutes) dakika sürer.","At this speed 1 GB takes about \(minutes) minute\(minutes==1 ? "":"s").")}
        return L("Bu hızla 1 GB yaklaşık \(Int((seconds/3600).rounded())) saat sürer.","At this speed 1 GB takes about \(Int((seconds/3600).rounded())) hours.")
    }
}

// Panel metinlerinin sayı biçimi: Türkçede ondalık virgül ve öndeki yüzde işareti.
func localNumber(_ text:String)->String { appIsTurkish ? text.replacingOccurrences(of:".",with:","):text }
func pct(_ value:Double?)->String {
    guard let value,value.isFinite else {return "—"}
    return String(format:appIsTurkish ? "%%%.0f":"%.0f%%",value)
}
/// Bellek, Apple'ın "24 GB" dediği ölçekte (1024 tabanı) yazılır.
func memoryText(_ value:Double)->String { localNumber(gib(value))+" GB" }
func diskText(_ value:Double)->String { bytes(finiteCount(value)) }
/// Sayı ile birim arasında boşluk ("3,4 GB").
func bytes(_ count:UInt64)->String { spacedUnit(compactBytes(count)) }
func speed(_ value:Double?)->String { spacedUnit(rate(value)) }
func spacedUnit(_ text:String)->String {
    guard let index=text.firstIndex(where:{$0.isLetter}) else {return localNumber(text)}
    return localNumber(String(text[..<index]))+" "+text[index...]
}
