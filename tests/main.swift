import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
var count = 0
func check(_ value: @autoclosure () -> Bool, _ title: String) { guard value() else { fatalError(title) }; count += 1; print("PASS \(title)") }
func reject(_ title:String,_ work:() throws -> Void) { do { try work(); fatalError(title) } catch { count += 1; print("PASS \(title)") } }
func data(_ string:String)->Data { Data(string.utf8) }
check(birthday("4.12")?.0 == 4,"day without year")
check(birthday("4.12.1990")?.1 == 12,"day with year")
check(birthday("29.2.2000") != nil,"leap")
check(birthday("29.2.1900") == nil,"non leap")
check(birthday("31.4") == nil,"invalid day")
check(birthday("1.13") == nil,"invalid month")
check(birthday(nil) == nil,"hidden date")
check(birthday("4.12.") == nil,"malformed date")
let json = """
{"response":{"count":4,"items":[{"id":1,"first_name":"Александр","last_name":"Тест","bdate":"4.12"},{"id":2,"bdate":"3.12"},{"id":3,"first_name":"Тест","bdate":"4.12","deactivated":"deleted"},{"id":4}]}}
"""
let result = try parseScan(data(json),day:4,month:12)
check(result.complete,"full result")
check(result.checked == 4,"checked count")
check(result.dated == 2,"dated count excluding deleted")
check(result.people.count == 1,"today only")
check(result.people.first?.name == "Александр Тест","name")
check(result.people.first?.link.absoluteString == "https://vk.ru/im?sel=1","ordinary VK link")
let partial = try parseScan(data("{\"response\":{\"count\":6000,\"items\":[{\"id\":1}]}}"),day:4,month:12)
check(!partial.complete,"partial explicitly detected")
let empty = try parseScan(data("{\"response\":{\"count\":0,\"items\":[]}}"),day:4,month:12)
check(empty.complete && empty.people.isEmpty,"empty friend list")
reject("duplicate friend") { _ = try parseScan(data("{\"response\":{\"count\":2,\"items\":[{\"id\":1},{\"id\":1}]}}"),day:4,month:12) }
reject("negative id") { _ = try parseScan(data("{\"response\":{\"count\":1,\"items\":[{\"id\":-1}]}}"),day:4,month:12) }
reject("API error") { _ = try parseScan(data("{\"error\":{\"error_code\":5}}"),day:4,month:12) }
reject("malformed response") { _ = try parseScan(data("{}"),day:4,month:12) }
reject("missing nonempty list") { _ = try parseScan(data("{\"response\":{\"count\":1,\"items\":[]}}"),day:4,month:12) }
let req = try request(id:"123",key:"synthetic&key")
check(req.url?.absoluteString == "https://api.vk.com/method/friends.get","only official read endpoint")
check(req.httpMethod == "POST","POST")
let body = String(data:req.httpBody!,encoding:.utf8)!
check(body.contains("count=1000") && body.contains("fields=bdate"),"bounded read")
check(body.contains("access_token=synthetic%26key"),"secret encoded in body")
reject("invalid owner") { _ = try request(id:"-123",key:"fake") }
reject("invalid key") { _ = try request(id:"123",key:" ") }
check(wishes.count == 50 && Set(wishes).count == 50,"50 distinct wishes")
check(greeting(result.people[0],index:0).hasPrefix("Александр, с днём рождения!"),"personalized")
check(greeting(Person(id:2,first:"",last:""),index:-1).hasPrefix("С днём рождения!"),"fallback name")
let r1 = try parseScan(data("{\"response\":{\"count\":3,\"items\":[{\"id\":1,\"bdate\":\"4.12\"},{\"id\":2}]}}"),day:4,month:12)
let r2 = try parseScan(data("{\"response\":{\"count\":3,\"items\":[{\"id\":3,\"bdate\":\"4.12\"}]}}"),day:4,month:12)
var acc=ScanAccumulator(); try acc.add(r1)
check(acc.offset == 2 && acc.pages == 1 && acc.result?.complete == false,"pagination offset from actual records")
reject("duplicate across pages") { try acc.add(r1) }
check(acc.offset == 2 && acc.pages == 1,"failed page keeps prior result")
try acc.add(r2)
check(acc.result?.complete == true && acc.result?.people.count == 2 && acc.result?.dated == 2 && acc.pages == 2,"merge complete pages")
reject("no extra page after completion") {try acc.add(r2)}
var changed=ScanAccumulator();try changed.add(r1)
reject("changed count") {try changed.add(partial)}
let req2=try request(id:"123",key:"fake",offset:2500)
check(String(data:req2.httpBody!,encoding:.utf8)!.contains("offset=2500"),"request offset")
reject("negative offset") {_ = try request(id:"123",key:"fake",offset:-1)}
var emptyAcc=ScanAccumulator();try emptyAcc.add(empty)
check(emptyAcc.result?.complete == true,"empty scan completes")
let tooLarge = ScanResult(total:1001,checked:1001,dated:0,people:[],ids:Set((1...1001).map{Int64($0)}))
var oversized=ScanAccumulator();reject("page size cap") {try oversized.add(tooLarge)}
var synthetic=ScanAccumulator()
for offset in [0,1000,2000] {
    let n=min(1000,2731-offset)
    let ids=Set((offset+1...offset+n).map{Int64($0)})
    try synthetic.add(ScanResult(total:2731,checked:n,dated:n,people:[],ids:ids))
}
check(synthetic.result?.complete == true && synthetic.offset == 2731 && synthetic.pages == 3,"2731 records in three pages")
print("TOTAL \(count) PASS")
