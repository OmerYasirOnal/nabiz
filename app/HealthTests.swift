import Foundation
import SQLite3

/// Düz dilli durum mantığı, ayar geçişi, sayı biçimi ve yazı kontrastı. Sabit değerler; ölçüm ve kalıcı ayar kullanmaz.
func runHealthTests() {
    let gb=1_000_000_000.0
    let calm=Snapshot(cpu:20,gpu:10,memoryValid:true,ramUsed:15*1_073_741_824,ramTotal:24*1_073_741_824,compressed:0,swap:0,pressure:1,temperature:nil,fans:[],diskFree:300*gb,download:0,upload:0,today:Traffic(),week:Traffic(),cpuUser:nil,cpuSystem:nil,sensors:false,liveApps:nil,storageError:nil,date:Date(timeIntervalSince1970:0))
    func judge(_ s:Snapshot,cpu:Double?=20,apps:[AppLoad]=[],thermal:Int=0,threshold:Int=90)->Verdict {Health.evaluate(s,sustainedCPU:cpu,apps:apps,thermal:thermal,threshold:threshold,cores:8)}

    // Sakin: güvence var, eylem yok. Yüksek bellek yüzdesi tek başına sorun sayılmaz.
    precondition(judge(calm).severity == .calm && judge(calm).action==nil)
    var s=calm;s.ramUsed=23.5*1_073_741_824
    precondition(judge(s).severity == .calm)
    // Okunamayan değer hakkında güvence verilmez.
    s=calm;s.pressure=0;s.diskFree=nil
    precondition(!judge(s).detail.lowercased().contains(L("bellek","memory")) && !judge(s).detail.contains("disk"))
    // Süren işlemci yükü ve sorumlu uygulama; eşik kullanıcının seçimidir.
    let busy=judge(calm,cpu:92,apps:[AppLoad(name:"Xcode",cpu:480)])
    precondition(busy.severity == .busy && busy.detail.contains("Xcode") && busy.action == .activityMonitor)
    precondition(judge(calm,cpu:75,threshold:70).severity == .busy && judge(calm,cpu:75,threshold:80).severity == .calm)
    // Küçük pay sahibi uygulama suçlanmaz.
    precondition(!judge(calm,cpu:92,apps:[AppLoad(name:"Music",cpu:40)]).detail.contains("Music"))
    // Öncelik: ısı > bellek > disk > işlemci; ikinci sorun da anılır.
    s=calm;s.pressure=2;s.diskFree=5*gb
    let hot=judge(s,cpu:95,thermal:2)
    precondition(hot.severity == .attention && hot.headline==L("Mac'iniz ısındı","Your Mac is running hot") && hot.detail.contains(L("Bellek de azalıyor","Memory is also")))
    precondition(judge(s).headline==L("Bellek azalıyor","Memory is running low"))
    s=calm;s.diskFree=5*gb;precondition(judge(s).action == .storage)
    s.diskFree=Health.lowDisk;precondition(judge(s).severity == .calm)

    // Anlık sıçrama süren yük sayılmaz.
    precondition(Health.sustained([99],interval:3)==nil)
    precondition(Health.sustained([10,10,10,10,100],interval:3)==28)
    precondition(Health.sustained(Array(repeating:95,count:15),interval:1)==95)
    precondition(Health.share(480,cores:8)==60 && Health.share(900,cores:8)==100)
    let merged=Health.friendly([AppLoad(name:"Google Chrome Helper (Renderer)",cpu:30),AppLoad(name:"Xcode",cpu:40),AppLoad(name:"Google Chrome",cpu:20)])
    precondition(merged.count==2 && merged[0].name=="Google Chrome" && merged[0].cpu==50)
    precondition(Health.friendlyName("com.apple.WebKit.WebContent").contains("Safari"))
    precondition(Health.gigabyteEstimate(4_600_000).contains("4") && Health.network(down:100,up:100).0==L("İnternet kullanımı düşük","Little internet use"))
    precondition(pct(38)==(appIsTurkish ? "%38":"38%") && pct(nil)=="—" && pct(.nan)=="—")
    precondition(bytes(3_400_000_000)==(appIsTurkish ? "3,4 GB":"3.4 GB"))

    // Ayarlar: geçici alanda; gerçek tercihlere dokunulmaz.
    let suite="nabiz-prefs-test-"+UUID().uuidString,original=Prefs.store
    func fresh(_ values:[String:Any]=[:]) {
        UserDefaults.standard.removePersistentDomain(forName:suite)
        let store=UserDefaults(suiteName:suite)!;for (key,value) in values {store.set(value,forKey:key)}
        Prefs.store=store
    }
    defer {Prefs.store=original;UserDefaults.standard.removePersistentDomain(forName:suite)}
    // Hiç ayara girmemiş 1.6 kullanıcısı (yalnız kayıt dosyası var): görünüm aynen kalır, karşılama çıkmaz.
    fresh();Prefs.prepare(existingData:true)
    precondition(Prefs.menuItems==[.cpu] && Prefs.networkMode==1 && Prefs.showPanelOnLaunch && Prefs.panelDetails && !Prefs.welcomePending)
    // Ayar yapmış 1.6 kullanıcısı.
    fresh(["menuMode":1,"networkMode":2,"cpuThreshold":70,"liveApps":false]);Prefs.prepare(existingData:false)
    precondition(Prefs.menuItems==[.memory] && Prefs.networkMode==2 && Prefs.cpuThreshold==70 && !Prefs.liveApps && !Prefs.welcomePending)
    // Yeni kurulum: sade başlar, bir kez karşılanır.
    fresh();Prefs.prepare(existingData:false)
    precondition(Prefs.menuItems==[.status,.cpu] && Prefs.networkMode==0 && !Prefs.showPanelOnLaunch && !Prefs.panelDetails && Prefs.welcomePending)
    Prefs.welcomePending=false;Prefs.prepare(existingData:false);precondition(!Prefs.welcomePending)
    // Sistem öğesi ağ açıkken gizlenir, son seçimle geri gelir; ikisi birden gizlenemez.
    fresh(["menuMode":1]);Prefs.systemItemVisible=false
    precondition(Prefs.menuItems.isEmpty && !Prefs.systemItemVisible && Prefs.menuMode==1)
    Prefs.systemItemVisible=true;precondition(Prefs.menuItems==[.memory])
    Prefs.systemItemVisible=false;Prefs.networkMode=0;precondition(Prefs.menuItems==[.status])
    // Eski sürüme dönülürse okunacak anahtar da güncel; bozuk değer yok sayılır.
    Prefs.menuItems=[.gpu,.memory];precondition(Prefs.menuItems==[.memory,.gpu] && Prefs.menuMode==1)
    Prefs.store.set(["bozuk"],forKey:"menuItems");precondition(Prefs.menuItems==[.status])
    Prefs.panelMetrics=[.cpu,.disk];precondition(Prefs.panelMetrics==[.cpu,.disk])

    // Yazı kontrastı (WCAG AA 4,5:1): her yön, açık ve koyu, bütün yazı renkleri.
    for look in Look.allCases {
        let p=look.palette
        for (mode,pick) in [("light",{(t:Tone) in t.light}),("dark",{(t:Tone) in t.dark})] {
            for (name,tone) in [("text",p.text),("dim",p.dim),("faint",p.faint),("accent",p.accent),("busy",p.busy),("attention",p.attention),("down",p.down),("up",p.up)] {
                for ground in [p.background,p.surface] {
                    let ratio=Tone.contrast(pick(tone),pick(ground))
                    precondition(ratio>=4.5,"\(look) \(mode) \(name): \(ratio)")
                }
            }
            precondition(Tone.contrast(pick(p.onAccent),pick(p.accent))>=4.5,"\(look) \(mode) onAccent")
            for field in [p.calmField,p.busyField,p.attentionField,p.networkField] {precondition(Tone.contrast(0xFFFFFF,pick(field))>=4.5,"\(look) \(mode) field")}
        }
    }
    print("PASS: plain-language status, settings migration, hideable menu items, number formats and text contrast")
}

/// Geçmişte işlemci ve bellek yoğunluğu. 1.6 kaydı bozulmadan okunur, eski sürüm aynı dosyaya yazmayı sürdürebilir.
func runLoadHistoryTests() throws {
    let directory=FileManager.default.temporaryDirectory.appendingPathComponent("nabiz-load-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:directory)}
    let noon=Calendar.current.startOfDay(for:Date()),old=Int64(noon.timeIntervalSince1970)/60*60
    func raw(_ sql:String) {
        var db:OpaquePointer?;precondition(sqlite3_open(directory.appendingPathComponent("metrics.sqlite3").path,&db)==SQLITE_OK)
        let status=sqlite3_exec(db,sql,nil,nil,nil);sqlite3_close(db);precondition(status==SQLITE_OK,sql)
    }
    // 1.6 dosyası: yoğunluk tablosu yok.
    raw("CREATE TABLE traffic(day TEXT PRIMARY KEY, received INTEGER NOT NULL, sent INTEGER NOT NULL);CREATE TABLE minutes(time INTEGER PRIMARY KEY, seconds REAL, high REAL, temp REAL, apps TEXT);INSERT INTO minutes VALUES(\(old),60,12,80,'[]')")
    let end=noon.addingTimeInterval(3600)
    do {
        let ledger=Ledger(directory:directory);precondition(ledger.error==nil)
        let before=ledger.summary(days:1,at:end)
        precondition(before.minutes==1 && before.highSeconds==12 && before.strainSeconds==12 && before.busySeconds==0)
        // Aynı dakikada: 3 sn işlemci, 3 sn işlemci ve bellek, 3 sn sakin. Birleşim iki kez sayılmaz.
        let at=noon.addingTimeInterval(120)
        ledger.record(at:at,elapsed:3,high:false,temperature:nil,apps:[AppLoad(name:"Test",cpu:90)],enabled:true,busy:true)
        ledger.record(at:at,elapsed:3,high:false,temperature:nil,apps:[],enabled:true,busy:true,tight:true)
        ledger.record(at:at,elapsed:3,high:false,temperature:nil,apps:[],enabled:true)
        let after=ledger.summary(days:1,at:end)
        precondition(after.storageError==nil && after.seconds==69 && after.highSeconds==12)
        precondition(after.busySeconds==6 && after.tightSeconds==3 && after.strainSeconds==18)
        precondition(after.buckets[0].strain==18 && after.applications.first?.name=="Test")
    }
    // Eski sürüm sütun adı vermeden beş değer yazar; bu hâlâ geçerli olmalı.
    raw("INSERT INTO minutes VALUES(\(old+300),60,0,NULL,'[]')")
    let again=Ledger(directory:directory).summary(days:1,at:end)
    precondition(again.minutes==3 && again.strainSeconds==18 && again.storageError==nil)
}
