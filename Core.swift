import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct Person: Identifiable, Equatable {
    let id: Int64
    let first: String
    let last: String
    var name: String { [first,last].filter { !$0.isEmpty }.joined(separator: " ") }
    var link: URL { URL(string: "https://vk.ru/im?sel=\(id)")! }
}
struct ScanResult {
    let total: Int
    let checked: Int
    let dated: Int
    let people: [Person]
    let ids: Set<Int64>
    var complete: Bool { total == checked }
}
enum ScanError: Error { case input, malformed, api(Int), http(Int), transport }
private struct Envelope: Decodable {
    struct APIError: Decodable { let error_code: Int }
    struct Response: Decodable { let count: Int; let items: [Friend] }
    struct Friend: Decodable { let id: Int64; let first_name: String?; let last_name: String?; let bdate: String?; let deactivated: String? }
    let response: Response?
    let error: APIError?
}
func birthday(_ value: String?) -> (Int, Int)? {
    guard let value = value else { return nil }
    let p = value.split(separator: ".", omittingEmptySubsequences: false)
    guard (2...3).contains(p.count), p.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }), let d = Int(p[0]), let m = Int(p[1]), (1...12).contains(m), let y = p.count == 3 ? Int(p[2]) : 2000, (1...9999).contains(y) else { return nil }
    let leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
    guard (1...[31,leap ? 29 : 28,31,30,31,30,31,31,30,31,30,31][m-1]).contains(d) else { return nil }
    return (d,m)
}
func parseScan(_ data: Data, day: Int, month: Int) throws -> ScanResult {
    guard data.count <= 8_388_608, let e = try? JSONDecoder().decode(Envelope.self, from: data) else { throw ScanError.malformed }
    if let error = e.error { throw ScanError.api(error.error_code) }
    guard let r = e.response, r.count >= r.items.count, r.items.count <= 5000, r.count == 0 || !r.items.isEmpty else { throw ScanError.malformed }
    var seen = Set<Int64>(), people = [Person](), dated = 0
    for f in r.items {
        guard f.id > 0, seen.insert(f.id).inserted else { throw ScanError.malformed }
        guard f.deactivated == nil, let date = birthday(f.bdate) else { continue }
        dated += 1
        guard date.0 == day, date.1 == month else { continue }
        let first = (f.first_name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let last = (f.last_name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        people.append(Person(id: f.id, first: first, last: last))
    }
    return ScanResult(total:r.count, checked:seen.count, dated:dated, people:people, ids:seen)
}
// Merge only pages from a stable, duplicate-free list. Never claim completeness after a changed list.
struct ScanAccumulator {
    static let pageSize = 1000
    static let maxPages = 30
    private(set) var result: ScanResult?
    private(set) var pages = 0
    var offset: Int { result?.checked ?? 0 }
    mutating func add(_ page: ScanResult) throws {
        guard pages < Self.maxPages, page.checked <= Self.pageSize else { throw ScanError.malformed }
        if let old = result {
            guard !old.complete, old.total == page.total, page.checked > 0,
                  old.ids.isDisjoint(with: page.ids), old.checked + page.checked <= old.total else { throw ScanError.malformed }
            result = ScanResult(total:old.total, checked:old.checked + page.checked, dated:old.dated + page.dated, people:old.people + page.people, ids:old.ids.union(page.ids))
        } else { result = page }
        pages += 1
    }
}
func request(id: String, key: String, offset: Int = 0) throws -> URLRequest {
    guard offset >= 0, offset <= ScanAccumulator.maxPages * ScanAccumulator.pageSize, let n = Int64(id), n > 0, id.utf8.allSatisfy({(48...57).contains($0)}), !key.isEmpty, key.utf8.count <= 1024, key.utf8.allSatisfy({(33...126).contains($0)}) else { throw ScanError.input }
    var r = URLRequest(url:URL(string:"https://api.vk.com/method/friends.get")!, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:20)
    r.httpMethod = "POST"
    r.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField:"Content-Type")
    let allowed = CharacterSet(charactersIn:"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    let pairs = [("user_id",id),("fields","bdate"),("count",String(ScanAccumulator.pageSize)),("offset",String(offset)),("v","5.199"),("access_token",key)]
    r.httpBody = Data(pairs.map { $0.0 + "=" + $0.1.addingPercentEncoding(withAllowedCharacters:allowed)! }.joined(separator:"&").utf8)
    return r
}
func errorText(_ error: Error) -> String {
    switch error {
    case ScanError.input: return "Проверьте ID и сервисный ключ."
    case ScanError.api(let code): return "VK отклонил запрос. Код \(code)."
    case ScanError.http(let code): return "HTTP \(code)."
    case ScanError.malformed: return "Неполный или неподдерживаемый ответ VK."
    default: return "Не удалось получить ответ VK."
    }
}
let wishes = [
"Желаю крепкого здоровья, душевного спокойствия и радостных событий!",
"Пусть каждый день приносит хорошие новости и приятные встречи!",
"Желаю благополучия, удачи и исполнения самых важных желаний!",
"Пусть всё задуманное получается, а рядом будут хорошие люди!",
"Желаю счастья, здоровья и побольше поводов улыбаться!",
"Пусть в жизни будет больше тепла, радости и вдохновения!",
"Желаю отличного настроения, успехов и приятных сюрпризов!",
"Пусть новый год жизни будет добрым, интересным и счастливым!",
"Желаю сил, энергии и удачи во всех начинаниях!",
"Пусть каждый день будет наполнен приятными моментами!",
"Желаю гармонии, хороших новостей и благополучия!",
"Пусть всё важное складывается удачно, а мечты сбываются!",
"Желаю здоровья, радости и уверенности в завтрашнем дне!",
"Пусть впереди будет много счастливых дней и ярких впечатлений!",
"Желаю хорошего настроения, тепла и успехов в делах!",
"Пусть рядом всегда будут люди, с которыми легко и радостно!",
"Желаю мирных дней, здоровья и приятных перемен!",
"Пусть жизнь радует добрыми событиями и новыми возможностями!",
"Желаю благополучия и времени на всё, что по-настоящему дорого!",
"Пусть удача сопутствует, а поводов для радости становится больше!",
"Желаю вдохновения, спокойствия и исполнения желаний!",
"Пусть этот год принесёт много хорошего и запоминающегося!",
"Желаю крепкого здоровья и прекрасного настроения каждый день!",
"Пусть все важные планы удаются, а трудности остаются позади!",
"Желаю душевного тепла, радости и приятных неожиданностей!",
"Пусть в жизни будет больше счастливых встреч и добрых новостей!",
"Желаю удачи, благополучия и новых интересных событий!",
"Пусть каждый день даёт повод улыбнуться!",
"Желаю здоровья, внутреннего спокойствия и радости от жизни!",
"Пусть всё хорошее приумножается, а желания исполняются!",
"Желаю уверенности, сил и замечательных моментов!",
"Пусть этот день подарит много тёплых слов и улыбок!",
"Желаю лёгкости в делах и счастья в повседневных мелочах!",
"Пусть сбывается то, о чём мечтается, и радует то, что есть!",
"Желаю интересных открытий, здоровья и хорошего настроения!",
"Пусть будет больше времени для себя и любимых занятий!",
"Желаю добрых людей рядом и удачных решений!",
"Пусть каждый новый день приносит что-нибудь хорошее!",
"Желаю благополучия, новых возможностей и приятных встреч!",
"Пусть жизнь будет наполнена теплом и красивыми моментами!",
"Желаю здоровья, мира и радости в каждом дне!",
"Пусть всё, что важно, получается и приносит удовольствие!",
"Желаю позитивных перемен и много приятных впечатлений!",
"Пусть впереди ждёт много радостных событий!",
"Желаю спокойствия, удачи и хороших людей на пути!",
"Пусть этот год будет щедрым на добрые новости!",
"Желаю ярких моментов, сил и отличного самочувствия!",
"Пусть каждый день складывается удачно и радует мелочами!",
"Желаю здоровья, счастья и реализации намеченных планов!",
"Пусть всё будет хорошо, а жизнь чаще приятно удивляет!"
]
func greeting(_ p: Person, index: Int) -> String {
    let prefix = p.first.isEmpty ? "С днём рождения!" : "\(p.first), с днём рождения!"
    return prefix + " " + wishes[((index % wishes.count) + wishes.count) % wishes.count] + " 🎉"
}
