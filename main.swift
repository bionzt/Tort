import AppKit
import SwiftUI
import Security
import UniformTypeIdentifiers
import Foundation

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
struct Vault {
    private static let service = "local.tort.readonly"
    private static var query: [String:Any] { [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:"vk-service"] }
    static func read() -> String {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?; guard SecItemCopyMatching(q as CFDictionary,&item) == errSecSuccess, let d = item as? Data else { return "" }
        return String(data:d,encoding:.utf8) ?? ""
    }
    static func save(_ value: String) -> Bool {
        let d = Data(value.utf8)
        let status = SecItemUpdate(query as CFDictionary,[kSecValueData as String:d] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var q = query; q[kSecValueData as String] = d
        return SecItemAdd(q as CFDictionary,nil) == errSecSuccess
    }
    static func clear() -> Bool { let status = SecItemDelete(query as CFDictionary); return status == errSecSuccess || status == errSecItemNotFound }
}
final class Model: ObservableObject {
    @Published var theme = UserDefaults.standard.string(forKey:"theme") ?? "system"
    @Published var owner = UserDefaults.standard.string(forKey:"owner") ?? ""
    @Published var key = ""
    @Published var consent = false
    @Published var busy = false
    @Published var status = "Настройте доступ к VK, затем обновите список."
    @Published var result: ScanResult?
    @Published var current: Int64?
    @Published var draft = ""
    @Published var chosenApp = UserDefaults.standard.string(forKey:"experimentalRoute03") ?? ""
    @Published var marked = Set<Int64>()
    @Published var skipped = Set<Int64>()
    @Published var showSettings = false
    @Published var remember = false
    @Published var autoStart = UserDefaults.standard.bool(forKey:"autoStart")
    @Published var showConfirm = false
    private var scanOwner = "", scanDate = ""
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var nonce = UUID()
    private var variant = 0
    private var pagesRead = 0
    var person: Person? { result?.people.first(where: {$0.id == current}) }
    var pending: [Person] { (result?.people ?? []).filter{!marked.contains($0.id) && !skipped.contains($0.id)} }
    var themeScheme: ColorScheme? { theme == "dark" ? .dark : theme == "light" ? .light : nil }
    var dateLabel: String { let f = DateFormatter(); f.locale = Locale(identifier:"ru_RU"); f.dateFormat = "d MMMM"; return f.string(from:Date()) }
    private func dayKey() -> String { let f = DateFormatter(); f.locale = Locale(identifier:"en_US_POSIX"); f.calendar = Calendar(identifier:.gregorian); f.dateFormat = "yyyy-MM-dd"; return f.string(from:Date()) }
    func revokeLaunch() { UserDefaults.standard.set(false,forKey:"autoStart") }
    func setTheme(_ t:String) { theme=t; UserDefaults.standard.set(t,forKey:"theme") }
    func start() {
        key = Vault.read(); remember = !key.isEmpty
        consent = remember && !owner.isEmpty && autoStart
        if consent { scan() } else { showSettings = true }
    }
    func resetAccess() { autoStart=false; UserDefaults.standard.removeObject(forKey:"autoStart"); cancel(); result=nil; current=nil; draft=""; marked=[]; skipped=[]; consent=false; key=""; owner=""; UserDefaults.standard.removeObject(forKey:"owner"); let ok = Vault.clear(); status = ok ? "Доступ удалён." : "Не удалось удалить ключ из связки ключей." }
    func chooseMessenger() {
        let p = NSOpenPanel(); p.title = "Выберите VK Messenger или PWA ВКонтакте"; p.directoryURL = URL(fileURLWithPath:"/Applications"); p.allowedContentTypes = [.applicationBundle]; p.canChooseFiles=true; p.canChooseDirectories=false; p.allowsMultipleSelection=false
        if p.runModal() == .OK, let url = p.url { chosenApp=url.path; UserDefaults.standard.set(chosenApp,forKey:"experimentalRoute03") }
    }
    func clearMessenger() { chosenApp=""; UserDefaults.standard.removeObject(forKey:"experimentalRoute03") }
    func cancel() { nonce=UUID(); task?.cancel(); session?.invalidateAndCancel(); task=nil; session=nil; busy=false }
    func scan() {
        guard !busy, consent else { return }
        let id = owner.trimmingCharacters(in:.whitespacesAndNewlines), secret = key.trimmingCharacters(in:.whitespacesAndNewlines)
        do { _ = try request(id:id,key:secret) } catch { status=errorText(error); return }
        if remember { guard Vault.save(secret) else { status="Не удалось сохранить ключ в Keychain. Снимите отметку сохранения."; return }; UserDefaults.standard.set(id,forKey:"owner") }
        else { guard Vault.clear() else { status="Не удалось удалить прежний ключ из Keychain."; return }; UserDefaults.standard.removeObject(forKey:"owner") }
        UserDefaults.standard.set(remember && autoStart && consent,forKey:"autoStart"); owner=id; showSettings=false; busy=true; pagesRead=0; result=nil; current=nil; draft=""; skipped=[]; marked=[]; status="Проверяем доступные даты рождения…"
        let date=dayKey(), token=UUID(); nonce=token
        let c=Calendar(identifier:.gregorian), now=Date(), day=c.component(.day,from:now), month=c.component(.month,from:now)
        let cfg=URLSessionConfiguration.ephemeral; cfg.httpShouldSetCookies=false; cfg.httpCookieStorage=nil; cfg.urlCredentialStorage=nil; cfg.urlCache=nil; cfg.timeoutIntervalForResource=25
        let s=URLSession(configuration:cfg,delegate:NoRedirect(),delegateQueue:nil); session=s
        fetchPage(session:s, id:id, secret:secret, date:date, day:day, month:month, token:token, accumulator:ScanAccumulator())
    }
    private func fetchPage(session s:URLSession, id:String, secret:String, date:String, day:Int, month:Int, token:UUID, accumulator:ScanAccumulator) {
        guard nonce == token, busy else { return }
        guard dayKey() == date, consent, owner.trimmingCharacters(in:.whitespacesAndNewlines) == id, key.trimmingCharacters(in:.whitespacesAndNewlines) == secret else { cancel(); status="Дата или доступ изменились. Обновите список."; return }
        let req:URLRequest
        do { req = try request(id:id,key:secret,offset:accumulator.offset) }
        catch { cancel(); status=errorText(error); return }
        task=s.dataTask(with:req) { [weak self] data,response,error in
            let outcome: Result<ScanAccumulator,Error>
            do {
                if error != nil { throw ScanError.transport }
                guard let h=response as? HTTPURLResponse else { throw ScanError.transport }
                guard h.statusCode == 200 else { throw ScanError.http(h.statusCode) }
                guard let d=data else { throw ScanError.malformed }
                var next=accumulator
                try next.add(parseScan(d,day:day,month:month))
                outcome = .success(next)
            } catch { outcome = .failure(error) }
            DispatchQueue.main.async {
                guard let self=self, self.nonce==token else { return }
                guard self.dayKey()==date, self.consent, self.owner.trimmingCharacters(in:.whitespacesAndNewlines)==id, self.key.trimmingCharacters(in:.whitespacesAndNewlines)==secret else { self.cancel(); self.status="Дата или доступ изменились. Обновите список."; return }
                switch outcome {
                case .failure(let e):
                    self.finishScan(accumulator,id:id,date:date,warning:errorText(e))
                case .success(let next):
                    guard let r=next.result else { self.finishScan(next,id:id,date:date,warning:"Пустой результат."); return }
                    self.pagesRead=next.pages
                    if r.complete { self.finishScan(next,id:id,date:date,warning:nil) }
                    else if next.pages >= ScanAccumulator.maxPages { self.finishScan(next,id:id,date:date,warning:"Достигнут предел страниц.") }
                    else {
                        self.status="Проверено \(r.checked) из \(r.total)…"
                        // Sequential, paced read-only requests; no automatic retry on errors.
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.5) { [weak self] in
                            self?.fetchPage(session:s,id:id,secret:secret,date:date,day:day,month:month,token:token,accumulator:next)
                        }
                    }
                }
            }
        }; task?.resume()
    }
    private func finishScan(_ accumulator:ScanAccumulator,id:String,date:String,warning:String?) {
        busy=false; session?.finishTasksAndInvalidate(); session=nil; task=nil
        pagesRead=accumulator.pages
        guard let r=accumulator.result else { status=warning ?? "Нет результата."; return }
        scanOwner=id; scanDate=date; result=r; marked=readMarks()
        status=r.complete && warning == nil ? "Проверено \(r.checked) из \(r.total) · без доступной даты: \(r.checked-r.dated)" : "Частичная выборка: \(r.checked) из \(r.total). \(warning ?? "Полнота не подтверждена.")"
        next()
    }
    private func readMarks() -> Set<Int64> {
        let d=UserDefaults.standard
        guard d.string(forKey:"markDate")==scanDate, d.string(forKey:"markOwner")==scanOwner else { return [] }
        return Set((d.stringArray(forKey:"marks") ?? []).compactMap{Int64($0)})
    }
    private func currentDay() -> Bool { if scanDate != dayKey() { status="Дата изменилась. Обновите список."; return false }; return true }
    func next() { current=pending.first?.id; variant=Int((current ?? 0) % Int64(wishes.count)); draft=person.map{greeting($0,index:variant)} ?? "" }
    func select(_ p:Person) { current=p.id; variant=Int(p.id % Int64(wishes.count)); draft=greeting(p,index:variant) }
    func other() { guard let p=person else {return}; variant+=1; draft=greeting(p,index:variant) }
    func skip() { guard let p=person else {return}; skipped.insert(p.id); next() }
    func restoreSkipped() { skipped=[]; next() }
    func openChat(web:Bool) {
        guard currentDay(), let p=person, !marked.contains(p.id), !draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {return}
        let clipboard=NSPasteboard.general; clipboard.clearContents(); guard clipboard.setString(draft,forType:.string) else {status="Не удалось скопировать текст."; return}
        if !web && !chosenApp.isEmpty {
            let url=URL(fileURLWithPath:chosenApp)
            guard FileManager.default.fileExists(atPath:url.path) else { status="Приложение не найдено. Выберите его в настройках или откройте веб-диалог."; return }
            let config=NSWorkspace.OpenConfiguration(); config.activates=true
            NSWorkspace.shared.open([p.link],withApplicationAt:url,configuration:config) { _,error in DispatchQueue.main.async { self.status = error == nil ? "Текст скопирован. Проверьте, открылся ли нужный диалог VK." : "Приложение не приняло ссылку. Используйте веб-диалог." } }
        } else { status=NSWorkspace.shared.open(p.link) ? "Текст скопирован. Проверьте адресата перед отправкой." : "Не удалось открыть ссылку." }
    }
    func mark() { guard currentDay(), let p=person, !marked.contains(p.id) else{return}; marked.insert(p.id); let d=UserDefaults.standard; d.set(scanDate,forKey:"markDate"); d.set(scanOwner,forKey:"markOwner"); d.set(marked.map{String($0)},forKey:"marks"); next() }
    func report() { let r=result; let text="Tort 0.3.1 · READ ONLY\nAPI friends.get 5.199\nПроверено: \(r?.checked ?? 0)/\(r?.total ?? 0)\nСтраниц: \(pagesRead)\nДоступных дат: \(r?.dated ?? 0)\nИменинников: \(r?.people.count ?? 0)\nРучных отметок: \((r?.people ?? []).filter{marked.contains($0.id)}.count)\nПолнота: \(r?.complete == true ? "возвращённый список" : "не подтверждена")\nМаршрут: \(chosenApp.isEmpty ? "стандартная HTTPS-ссылка" : "экспериментальный клиент")\nАвтоотправка: OFF"; NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text,forType:.string) }
}
struct Glass<Content:View>:View {
    let content:Content
    init(@ViewBuilder content:()->Content){self.content=content()}
    var body:some View { content.padding(16).background(.regularMaterial,in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.white.opacity(0.20),lineWidth:1)) }
}
struct Dashboard:View {
    @ObservedObject var model:Model
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            header
            HStack(spacing:10){ metric("Сегодня",model.result?.people.count ?? 0); metric("Поздравлено",(model.result?.people ?? []).filter{model.marked.contains($0.id)}.count); metric("Осталось",model.pending.count + model.skipped.count) }
            HStack(alignment:.top,spacing:12){ queue.frame(width:180); detail.frame(maxWidth:.infinity) }
            Text(model.status).font(.caption).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack { Text("Отправка вручную · 50 текстов").font(.caption).foregroundColor(.secondary); Spacer(); Button("Отчёт"){model.report()} }
        }.padding(20).frame(minWidth:610,minHeight:455).background(LinearGradient(colors:[Color.pink.opacity(0.13),Color.orange.opacity(0.09),Color.clear],startPoint:.topLeading,endPoint:.bottomTrailing)).accentColor(Color(red:0.73,green:0.27,blue:0.43)).preferredColorScheme(model.themeScheme).sheet(isPresented:$model.showSettings){ settings.preferredColorScheme(model.themeScheme) }.alert("Поздравление отправлено?",isPresented:$model.showConfirm){ Button("Отмена",role:.cancel){}; Button("Да, я отправил"){model.mark()} } message: {Text("Отметка будет записана с ваших слов. Доставка VK не проверяется.")}
    }
    var header:some View {
        HStack { Text("🎂").font(.system(size:32)); VStack(alignment:.leading,spacing:2){Text("Tort").font(.system(size:27,weight:.bold,design:.rounded)); Text(model.dateLabel).font(.caption).foregroundColor(.secondary)}; Spacer(); Button { model.setTheme(model.theme == "dark" ? "light" : "dark") } label:{Image(systemName:model.theme == "dark" ? "sun.max" : "moon").font(.system(size:17))}.help("Светлая / тёмная тема"); Button {model.showSettings=true} label:{Image(systemName:"gearshape").font(.system(size:17))}.disabled(model.busy); if model.busy {ProgressView().scaleEffect(0.65); Button("Стоп"){model.cancel(); model.status="Проверка отменена."}} else {Button("Обновить"){if model.consent {model.scan()} else {model.showSettings=true}}} }
    }
    func metric(_ label:String,_ value:Int)->some View { Glass { VStack(alignment:.leading,spacing:4){Text(label).font(.caption).foregroundColor(.secondary); Text(model.result == nil ? "—" : String(value)).font(.system(size:27,weight:.semibold,design:.rounded)).foregroundColor(.accentColor)}.frame(maxWidth:.infinity,alignment:.leading) } }
    var queue:some View { Glass { VStack(alignment:.leading,spacing:8){Text("Очередь").font(.headline); ScrollView { VStack(alignment:.leading,spacing:4){ForEach(model.pending){p in Button {model.select(p)} label:{ Text(p.name.isEmpty ? "Именинник" : p.name).lineLimit(2).padding(7).frame(maxWidth:.infinity,alignment:.leading).background(p.id==model.current ? Color.pink.opacity(0.18):Color.clear,in:RoundedRectangle(cornerRadius:8)) }.buttonStyle(.plain)}}}.frame(minHeight:145,maxHeight:210); if !model.skipped.isEmpty {Button("Вернуть пропущенных"){model.restoreSkipped()}.font(.caption)} }.frame(maxWidth:.infinity,alignment:.leading) } }
    var detail:some View { Glass { VStack(alignment:.leading,spacing:10){ if let p=model.person {Text(p.name.isEmpty ? "Именинник" : p.name).font(.title2.bold()); Text("Сегодня день рождения").font(.caption).foregroundColor(.secondary); TextEditor(text:$model.draft).font(.system(size:14)).frame(minHeight:80,maxHeight:105); HStack{Button("Другой текст"){model.other()}; Spacer(); Button("Пропустить"){model.skip()}}; Button(action:{model.openChat(web:false)}) {Text("Поздравить в VK").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).controlSize(.large); HStack {Button("Веб-диалог"){model.openChat(web:true)}; Spacer(); Button("Я отправил"){model.showConfirm=true}} } else {Text(model.result == nil ? "Готовы к проверке" : "Очередь на сегодня пуста").font(.title2.bold()); Text(model.result == nil ? "Укажите ключ и ID в настройках." : "Пропущенные: \(model.skipped.count). Скрытые даты и доставку VK не видим.").foregroundColor(.secondary); Spacer(minLength:80)} }.frame(maxWidth:.infinity,alignment:.leading) } }
    var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Настройки").font(.title2.bold())
            accessSettings
            Divider()
            routingSettings
            themePicker
            Text(model.status).font(.caption).foregroundColor(.secondary)
            settingsActions
        }.padding(22).frame(width: 490)
    }
    var accessSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Числовой ID личного профиля", text: $model.owner)
                .onChange(of: model.owner) { _ in model.revokeLaunch() }
            SecureField("Сервисный ключ VK", text: $model.key)
                .onChange(of: model.key) { _ in model.revokeLaunch() }
            Toggle("Сохранить ключ в Keychain и ID на этом Mac", isOn: $model.remember)
                .onChange(of: model.remember) { _ in model.revokeLaunch() }
            Toggle("Подтверждаю допустимость чтения дат друзей для этой цели по условиям VK", isOn: $model.consent)
                .onChange(of: model.consent) { _ in model.revokeLaunch() }
                .fixedSize(horizontal: false, vertical: true)
            Toggle("Проверять именинников при запуске", isOn: $model.autoStart)
                .onChange(of: model.autoStart) { _ in model.revokeLaunch() }
                .disabled(!model.remember || !model.consent)
        }
    }
    var routingSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Открывать диалоги").font(.headline)
            Text(model.chosenApp.isEmpty ? "Веб-диалог VK" : URL(fileURLWithPath:model.chosenApp).lastPathComponent).foregroundColor(.secondary)
            HStack {
                Button("Клиент (эксперимент)…") { model.chooseMessenger() }
                Button("Браузер") { model.clearMessenger() }
            }
            Text("Веб-диалог проверен на Mac. Messenger и PWA при прямом запуске не открыли адресата. Экспериментальный режим не гарантирует переход. Отправка вручную.").font(.caption).foregroundColor(.secondary)
        }
    }
    var themePicker: some View {
        Picker("Тема", selection: Binding(get: {model.theme}, set: {model.setTheme($0)})) {
            Text("Системная").tag("system")
            Text("Светлая").tag("light")
            Text("Тёмная").tag("dark")
        }.pickerStyle(.segmented)
    }
    var settingsActions: some View {
        HStack {
            Button("Удалить доступ") { model.resetAccess() }
            Spacer()
            Button("Закрыть") { model.showSettings = false }
            Button("Собрать именинников") { model.scan() }
                .buttonStyle(.borderedProminent).disabled(!model.consent || model.busy)
        }
    }

}
final class Delegate:NSObject,NSApplicationDelegate {
    let model=Model(); var window:NSWindow?
    func applicationDidFinishLaunching(_ notification:Notification){
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:650,height:480),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        w.title="Tort"; w.titleVisibility = .visible; w.titlebarAppearsTransparent=false; w.isReleasedWhenClosed=false; w.minSize=NSSize(width:620,height:490)
        let host=NSHostingView(rootView:Dashboard(model:model)); w.contentView=host; w.center(); w.makeKeyAndOrderFront(nil); window=w; NSApp.activate(ignoringOtherApps:true); model.start()
        let menu=NSMenu(); let item=NSMenuItem(); menu.addItem(item); let app=NSMenu(); app.addItem(withTitle:"Завершить Tort",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q"); item.submenu=app; let editItem=NSMenuItem(); menu.addItem(editItem); let edit=NSMenu(title:"Правка"); edit.addItem(withTitle:"Вырезать",action:#selector(NSText.cut(_:)),keyEquivalent:"x"); edit.addItem(withTitle:"Копировать",action:#selector(NSText.copy(_:)),keyEquivalent:"c"); edit.addItem(withTitle:"Вставить",action:#selector(NSText.paste(_:)),keyEquivalent:"v"); edit.addItem(withTitle:"Выделить всё",action:#selector(NSText.selectAll(_:)),keyEquivalent:"a"); editItem.submenu=edit; NSApp.mainMenu=menu
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func applicationWillTerminate(_ notification:Notification){model.cancel()}
}
let app=NSApplication.shared
let delegate=Delegate()
app.setActivationPolicy(.regular); app.delegate=delegate; app.run()
