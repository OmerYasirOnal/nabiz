import Foundation
#if NABIZ_APPSTORE
import StoreKit
#endif

/// Mağaza puan isteği. Yalnız sistem penceresi (SKStoreReviewController); özel soru, yıldız ya da ödül yok.
/// Karar `ReviewPolicy.decide` içinde saf ve test edilebilir; sayaçlar UserDefaults'ta tutulur.
struct ReviewState: Equatable {
    /// Kullanıcının paneli kendisi açtığı ayrı günlerin sayısı.
    var usageDays=0
    /// Son sayılan gün (yyyy-MM-dd, yerel takvim).
    var lastUsageDay=""
    var lastRequest:Date?
    var lastRequestVersion=""
}

/// İstek anının bağlamı: yalnız kullanıcının kendi açtığı, sakin bir panel.
struct ReviewMoment {
    /// Panel menü çubuğu tıklamasıyla açıldı (açılışta kendiliğinden ya da Finder'dan değil).
    var userOpenedPanel:Bool
    /// Bu oturumda uygulama ne kadardır çalışıyor (saniye).
    var sessionSeconds:TimeInterval
    /// Yüksek CPU/RAM uyarısı, bellek baskısı ya da ısı sorunu var mı.
    var alerting:Bool
    var paused:Bool
    /// Yerel kayıt (SQLite) hatası var mı.
    var storageError:Bool
}

enum ReviewPolicy {
    static let minimumUsageDays=3
    static let minimumDaysBetweenRequests=30.0
    /// Açılış anında değil: oturum en az bu kadar sorunsuz sürmüş olmalı.
    static let minimumSessionSeconds:TimeInterval=10*60

    static func day(_ date:Date,calendar:Calendar = .current)->String {
        let c=calendar.dateComponents([.year,.month,.day],from:date)
        return String(format:"%04d-%02d-%02d",c.year ?? 0,c.month ?? 0,c.day ?? 0)
    }

    /// Kullanıcı paneli kendisi açtığında çağrılır; aynı gün yalnız bir kez sayar.
    static func recordUsage(_ state:ReviewState,now:Date,calendar:Calendar = .current)->ReviewState {
        let today=day(now,calendar:calendar)
        guard today != state.lastUsageDay else {return state}
        var next=state;next.usageDays+=1;next.lastUsageDay=today;return next
    }

    /// Saf karar: sistem puan penceresi şimdi istenebilir mi.
    static func decide(_ state:ReviewState,moment:ReviewMoment,version:String,now:Date)->Bool {
        guard moment.userOpenedPanel,!moment.alerting,!moment.paused,!moment.storageError else {return false}
        guard moment.sessionSeconds>=minimumSessionSeconds else {return false}
        guard state.usageDays>=minimumUsageDays else {return false}
        guard !version.isEmpty,state.lastRequestVersion != version else {return false}
        if let last=state.lastRequest, now.timeIntervalSince(last)<minimumDaysBetweenRequests*86_400 {return false}
        return true
    }

    static func markRequested(_ state:ReviewState,version:String,now:Date)->ReviewState {
        var next=state;next.lastRequest=now;next.lastRequestVersion=version;return next
    }
}

/// UserDefaults ile kalıcı sayaçlar.
struct ReviewStore {
    let defaults:UserDefaults
    init(defaults:UserDefaults = .standard) {self.defaults=defaults}
    var state:ReviewState {
        get {
            ReviewState(usageDays:max(0,defaults.integer(forKey:"review.usageDays")),
                        lastUsageDay:defaults.string(forKey:"review.lastUsageDay") ?? "",
                        lastRequest:defaults.object(forKey:"review.lastRequest") as? Date,
                        lastRequestVersion:defaults.string(forKey:"review.lastRequestVersion") ?? "")
        }
        nonmutating set {
            defaults.set(newValue.usageDays,forKey:"review.usageDays")
            defaults.set(newValue.lastUsageDay,forKey:"review.lastUsageDay")
            defaults.set(newValue.lastRequest,forKey:"review.lastRequest")
            defaults.set(newValue.lastRequestVersion,forKey:"review.lastRequestVersion")
        }
    }
}

/// Yalnız Mac App Store kopyası: derleme bayrağı NABIZ_APPSTORE ve paketin içinde App Store makbuzu.
/// Kaynaktan derlenen sürümde StoreKit hiç bağlanmaz ve istek yapılmaz.
enum StoreReview {
    static var isAppStoreCopy:Bool {
        #if NABIZ_APPSTORE
        guard let receipt=Bundle.main.appStoreReceiptURL else {return false}
        return FileManager.default.fileExists(atPath:receipt.path)
        #else
        return false
        #endif
    }
    static var version:String { Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "" }

    /// Kullanıcı paneli kendisi açtığında: bugünü kullanım günü olarak sayar.
    static func recordUsage(store:ReviewStore=ReviewStore(),now:Date=Date()) {
        guard isAppStoreCopy else {return}
        store.state=ReviewPolicy.recordUsage(store.state,now:now)
    }

    /// Panel hâlâ öndeyken çağrılır; koşullar uygunsa sistem penceresini ister. İstek yapıldıysa true.
    @discardableResult
    static func requestIfAppropriate(moment:ReviewMoment,store:ReviewStore=ReviewStore(),now:Date=Date())->Bool {
        guard isAppStoreCopy else {return false}
        let state=store.state
        guard ReviewPolicy.decide(state,moment:moment,version:version,now:now) else {return false}
        store.state=ReviewPolicy.markRequested(state,version:version,now:now)
        #if NABIZ_APPSTORE
        SKStoreReviewController.requestReview()
        #endif
        return true
    }
}
