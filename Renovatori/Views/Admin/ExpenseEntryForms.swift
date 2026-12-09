import PhotosUI
import SwiftUI

/// "ხარჯის ჩანაწერის დამატება / რედაქტირება" (`views/pages/expenses-add-expense-page`,
/// `expenses-edit-expense-page`), sent as multipart to `POST /admin/expenses/:id/expenses` or
/// `PUT /admin/expenses/:id/expenses/:entryId` so photos can go with it.
struct ExpenseItemFormView: View {
    private enum Field: String {
        case expenseType, expenseDate, amount, comment
    }

    let expense: ExpenseDetail
    /// The row being edited; nil adds a new one.
    let item: ExpenseDetail.Item?
    let onSaved: (ExpenseDetail) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var expenseTypes: [ExpenseTypeOption] = []
    /// Empty selection is the placeholder; a type must be chosen before saving.
    @State private var expenseTypeID: String
    @State private var expenseDate: Date
    @State private var amount: String
    @State private var comment: String
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var photos: [SelectedPhoto] = []
    @State private var sendTelegram = false

    @State private var fieldErrors: [Field: String] = [:]
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    init(expense: ExpenseDetail, item: ExpenseDetail.Item? = nil, onSaved: @escaping (ExpenseDetail) -> Void) {
        self.expense = expense
        self.item = item
        self.onSaved = onSaved
        _expenseTypeID = State(initialValue: item?.expenseType?.id ?? "")
        _expenseDate = State(initialValue: item?.expenseDate ?? Date())
        // Whole amounts without a trailing ".0", like the web's number input.
        _amount = State(initialValue: item.map { PaidAmountFormView.inputText($0.amount) } ?? "")
        _comment = State(initialValue: item?.comment ?? "")
    }

    var body: some View {
        Form {
            ExpenseContextSection(expense: expense)

            Section {
                FormFieldRow(title: "ხარჯის ტიპი", error: fieldErrors[.expenseType]) {
                    Picker("ხარჯის ტიპი", selection: $expenseTypeID) {
                        Text("აირჩიე ხარჯის ტიპი").tag("")
                        ForEach(expenseTypes) { type in
                            Text(type.title).tag(type.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                FormFieldRow(title: "ხარჯის თარიღი", error: fieldErrors[.expenseDate]) {
                    DatePicker("ხარჯის თარიღი", selection: $expenseDate, displayedComponents: .date)
                        .labelsHidden()
                }
                FormFieldRow(title: "თანხა (₾)", error: fieldErrors[.amount]) {
                    TextField("0.00", text: $amount)
                        .keyboardType(.decimalPad)
                }
                FormFieldRow(title: "კომენტარი", isRequired: false, error: fieldErrors[.comment]) {
                    TextField("კომენტარი", text: $comment, axis: .vertical)
                        .lineLimit(2...5)
                }
            }

            Section {
                if let existing = item?.images, !existing.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(existing.enumerated()), id: \.offset) { _, image in
                                RemoteImage(url: APIConfig.imageURL(image.thumbUrl))
                                    .frame(width: 72, height: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                }
                PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .images) {
                    Label(photos.isEmpty ? "სურათების დამატება" : "სურათების შეცვლა", systemImage: "photo.on.rectangle.angled")
                }
                if !photos.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(photos) { photo in
                                Image(uiImage: photo.preview)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 72, height: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(alignment: .topTrailing) {
                                        Button {
                                            remove(photo)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .symbolRenderingMode(.palette)
                                                .foregroundStyle(.white, .black.opacity(0.6))
                                        }
                                        .padding(2)
                                    }
                            }
                        }
                    }
                }
            } header: {
                Text("სურათები")
            } footer: {
                Text(item == nil ? "ატვირთვა არ არის სავალდებულო." : "ახალი სურათები არსებულს დაემატება.")
            }

            Section {
                Toggle("Telegram-ზე შეტყობინების გაგზავნა", isOn: $sendTelegram)
            } footer: {
                if let errorMessage {
                    FormErrorBanner(message: errorMessage)
                        .padding(.top, 4)
                }
            }

            Section {
                SubmitButton(title: item == nil ? "დამატება" : "შენახვა", isLoading: isSubmitting, action: submit)
            }
        }
        .navigationTitle(item == nil ? "ხარჯის დამატება" : "ხარჯის რედაქტირება")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("გაუქმება") { dismiss() }
                    .disabled(isSubmitting)
            }
        }
        .interactiveDismissDisabled(isSubmitting)
        .task { await loadTypes() }
        .onChange(of: photoItems) { _, items in
            Task { await loadPhotos(items) }
        }
    }

    // MARK: Photos

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        var loaded: [SelectedPhoto] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let photo = SelectedPhoto(data: data) {
                loaded.append(photo)
            }
        }
        photos = loaded
    }

    private func remove(_ photo: SelectedPhoto) {
        guard let index = photos.firstIndex(where: { $0.id == photo.id }) else { return }
        photos.remove(at: index)
        if photoItems.indices.contains(index) {
            photoItems.remove(at: index)
        }
    }

    // MARK: Submit

    private func loadTypes() async {
        guard expenseTypes.isEmpty else { return }
        let response = try? await APIClient.shared.send(
            Endpoint(method: .get, path: "admin/expense-types", requiresAuth: true),
            as: ExpenseTypesResponse.self
        )
        expenseTypes = response?.expenseTypes ?? []
    }

    private func submit() {
        errorMessage = nil
        fieldErrors = [:]
        guard !expenseTypeID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            fieldErrors[.expenseType] = "ხარჯის ტიპი სავალდებულოა."
            return
        }
        guard let parsedAmount = Double.parseMoney(amount) else {
            fieldErrors[.amount] = amount.trimmingCharacters(in: .whitespaces).isEmpty ? "თანხა სავალდებულოა." : "თანხა არასწორია."
            return
        }
        guard parsedAmount >= 0 else {
            fieldErrors[.amount] = "თანხა არ შეიძლება იყოს უარყოფითი."
            return
        }

        var form = MultipartForm()
        form.fields = [
            ("expenseType", expenseTypeID),
            ("expenseDate", DateFormatter.apiDay.string(from: expenseDate)),
            ("amount", String(parsedAmount)),
            ("comment", comment.trimmingCharacters(in: .whitespacesAndNewlines)),
            ("sendTelegramNotification", sendTelegram ? "true" : "false"),
        ]
        form.files = photos.enumerated().map { index, photo in
            MultipartForm.File(field: "images", fileName: "photo-\(index + 1).jpg", mimeType: "image/jpeg", data: photo.jpegData)
        }

        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                let response: ExpenseDetailResponse = try await APIClient.shared.send(Endpoint(
                    method: item == nil ? .post : .put,
                    path: item.map { "admin/expenses/\(expense.id)/expenses/\($0.id)" } ?? "admin/expenses/\(expense.id)/expenses",
                    form: form,
                    requiresAuth: true
                ))
                onSaved(response.expense)
                dismiss()
            } catch let error as APIError {
                for (key, message) in error.details ?? [:] {
                    if let field = Field(rawValue: key) {
                        fieldErrors[field] = message
                    }
                }
                if fieldErrors.isEmpty {
                    errorMessage = error.message
                }
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }
}

/// "ჩარიცხვის დამატება / რედაქტირება" (`views/pages/expenses-add-paid-amount-page`,
/// `expenses-edit-paid-amount-page`) → `POST /admin/expenses/:id/paid-amounts` or
/// `PUT /admin/expenses/:id/paid-amounts/:paidAmountId`.
struct PaidAmountFormView: View {
    private enum Field: String {
        case paidAmount, paidAmountDollar, paidAt, comment
    }

    let expense: ExpenseDetail
    /// The payment being edited; nil adds a new one.
    let payment: ExpenseDetail.PaidAmount?
    let onSaved: (ExpenseDetail, _ clientEmailSent: Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var paidAmount: String
    @State private var paidAmountDollar: String
    @State private var paidAt: Date
    @State private var comment: String
    @State private var sendTelegram = false
    @State private var sendClientEmail = false

    @State private var fieldErrors: [Field: String] = [:]
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    init(expense: ExpenseDetail, payment: ExpenseDetail.PaidAmount? = nil, onSaved: @escaping (ExpenseDetail, _ clientEmailSent: Bool) -> Void) {
        self.expense = expense
        self.payment = payment
        self.onSaved = onSaved
        _paidAmount = State(initialValue: payment.map { Self.inputText($0.paidAmount) } ?? "")
        // A zero dollar amount means "not given", so the field starts empty.
        _paidAmountDollar = State(initialValue: payment.flatMap { $0.paidAmountDollar > 0 ? Self.inputText($0.paidAmountDollar) : nil } ?? "")
        _paidAt = State(initialValue: payment?.paidAt ?? Date())
        _comment = State(initialValue: payment?.comment ?? "")
    }

    /// Whole amounts without a trailing ".0", like the web's number input.
    fileprivate static func inputText(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(value)
    }

    var body: some View {
        Form {
            ExpenseContextSection(expense: expense)

            Section {
                FormFieldRow(title: "ჩარიცხული თანხა (₾)", error: fieldErrors[.paidAmount]) {
                    TextField("0.00", text: $paidAmount)
                        .keyboardType(.decimalPad)
                }
                FormFieldRow(title: "ჩარიცხული თანხა ($)", isRequired: false, error: fieldErrors[.paidAmountDollar]) {
                    TextField("0.00", text: $paidAmountDollar)
                        .keyboardType(.decimalPad)
                }
                FormFieldRow(title: "ჩარიცხვის თარიღი", error: fieldErrors[.paidAt]) {
                    DatePicker("ჩარიცხვის თარიღი", selection: $paidAt, displayedComponents: .date)
                        .labelsHidden()
                }
                FormFieldRow(title: "კომენტარი", isRequired: false, error: fieldErrors[.comment]) {
                    TextField("კომენტარი", text: $comment, axis: .vertical)
                        .lineLimit(2...5)
                }
            }

            Section {
                Toggle("Telegram-ზე შეტყობინების გაგზავნა", isOn: $sendTelegram)
                Toggle("ელ-ფოსტაზე შეტყობინების გაგზავნა", isOn: $sendClientEmail)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("ელ-ფოსტა ეგზავნება მხოლოდ პროექტზე მიბმულ კლიენტს, თუ მისი ელ-ფოსტა დადასტურებულია.")
                    if let errorMessage {
                        FormErrorBanner(message: errorMessage)
                    }
                }
                .padding(.top, 4)
            }

            Section {
                SubmitButton(title: payment == nil ? "დამატება" : "შენახვა", isLoading: isSubmitting, action: submit)
            }
        }
        .navigationTitle(payment == nil ? "ჩარიცხვის დამატება" : "ჩარიცხვის რედაქტირება")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("გაუქმება") { dismiss() }
                    .disabled(isSubmitting)
            }
        }
        .interactiveDismissDisabled(isSubmitting)
    }

    private func submit() {
        errorMessage = nil
        fieldErrors = [:]

        let lari = Double.parseMoney(paidAmount)
        let dollars = Double.parseMoney(paidAmountDollar)
        if lari == nil {
            fieldErrors[.paidAmount] = paidAmount.trimmingCharacters(in: .whitespaces).isEmpty ? "ჩარიცხული თანხა სავალდებულოა." : "თანხა არასწორია."
        } else if let lari, lari < 0 {
            fieldErrors[.paidAmount] = "თანხა არ შეიძლება იყოს უარყოფითი."
        }
        if !paidAmountDollar.trimmingCharacters(in: .whitespaces).isEmpty {
            if dollars == nil {
                fieldErrors[.paidAmountDollar] = "თანხა არასწორია."
            } else if let dollars, dollars < 0 {
                fieldErrors[.paidAmountDollar] = "თანხა არ შეიძლება იყოს უარყოფითი."
            }
        }
        guard fieldErrors.isEmpty, let lari else { return }

        let request = PaidAmountRequest(
            paidAmount: lari,
            paidAmountDollar: dollars,
            paidAt: DateFormatter.apiDay.string(from: paidAt),
            comment: comment.trimmingCharacters(in: .whitespacesAndNewlines),
            sendTelegramNotification: sendTelegram,
            sendClientEmail: sendClientEmail
        )

        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                let response: PaidAmountResponse = try await APIClient.shared.send(Endpoint(
                    method: payment == nil ? .post : .put,
                    path: payment.map { "admin/expenses/\(expense.id)/paid-amounts/\($0.id)" } ?? "admin/expenses/\(expense.id)/paid-amounts",
                    body: request,
                    requiresAuth: true
                ))
                onSaved(response.expense, response.clientEmailSent)
                dismiss()
            } catch let error as APIError {
                for (key, message) in error.details ?? [:] {
                    if let field = Field(rawValue: key) {
                        fieldErrors[field] = message
                    }
                }
                if fieldErrors.isEmpty {
                    errorMessage = error.message
                }
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }
}

/// "დამატებითი მომსახურების დამატება / რედაქტირება" (`views/pages/expenses-add-additional-service-page`,
/// `expenses-edit-additional-service-page`) → `POST /admin/expenses/:id/additional-services` or
/// `PUT /admin/expenses/:id/additional-services/:serviceId`. One amount is enough: the other one is
/// converted live with the rate, like the web's `exchange-rate-converter.js`.
struct AdditionalServiceFormView: View {
    private enum Field: String {
        case title, exchangeRate, amount, amountDollar, serviceDate, comment
    }

    /// The amount the other one is calculated from.
    private enum Source {
        case lari, dollar
    }

    let expense: ExpenseDetail
    /// The service being edited; nil adds a new one.
    let service: ExpenseDetail.AdditionalService?
    let onSaved: (ExpenseDetail) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var exchangeRate: String
    @State private var amount: String
    @State private var amountDollar: String
    @State private var serviceDate: Date
    @State private var comment: String
    @State private var sendTelegram = false
    @State private var source: Source

    @State private var fieldErrors: [Field: String] = [:]
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    init(expense: ExpenseDetail, service: ExpenseDetail.AdditionalService? = nil, onSaved: @escaping (ExpenseDetail) -> Void) {
        self.expense = expense
        self.service = service
        self.onSaved = onSaved
        _title = State(initialValue: service?.title ?? "")
        // A new service starts from the last rate used on this project, like the web form.
        let rate = service?.exchangeRate ?? expense.lastExchangeRate
        _exchangeRate = State(initialValue: rate.map(PaidAmountFormView.inputText) ?? "")
        _amount = State(initialValue: service.map { PaidAmountFormView.inputText($0.amount) } ?? "")
        _amountDollar = State(initialValue: service.map { PaidAmountFormView.inputText($0.amountDollar) } ?? "")
        _serviceDate = State(initialValue: service?.serviceDate ?? Date())
        _comment = State(initialValue: service?.comment ?? "")
        // Lari is the source unless only dollars are filled, as on the web (saved rows have both).
        _source = State(initialValue: .lari)
    }

    var body: some View {
        Form {
            ExpenseContextSection(expense: expense)

            Section {
                FormFieldRow(title: "დასახელება", error: fieldErrors[.title]) {
                    TextField("მაგ: თაბაშირ-მუყაოს ჭერი", text: $title)
                }
                FormFieldRow(title: "კურსი (1 $ = ? ₾)", error: fieldErrors[.exchangeRate]) {
                    TextField("2.70", text: Binding(get: { exchangeRate }, set: { exchangeRate = $0; convert() }))
                        .keyboardType(.decimalPad)
                }
                FormFieldRow(title: "თანხა (₾)", error: fieldErrors[.amount]) {
                    TextField("0.00", text: Binding(get: { amount }, set: { amount = $0; source = .lari; convert() }))
                        .keyboardType(.decimalPad)
                }
                FormFieldRow(title: "თანხა ($)", error: fieldErrors[.amountDollar]) {
                    TextField("0.00", text: Binding(get: { amountDollar }, set: { amountDollar = $0; source = .dollar; convert() }))
                        .keyboardType(.decimalPad)
                }
                FormFieldRow(title: "თარიღი", error: fieldErrors[.serviceDate]) {
                    DatePicker("თარიღი", selection: $serviceDate, displayedComponents: .date)
                        .labelsHidden()
                }
                FormFieldRow(title: "კომენტარი", isRequired: false, error: fieldErrors[.comment]) {
                    TextField("კომენტარი", text: $comment, axis: .vertical)
                        .lineLimit(2...6)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("საკმარისია ერთი თანხის შევსება — მეორე კურსით ავტომატურად დაითვლება.")
                    Text("კომენტარს დამკვეთიც ხედავს.")
                }
            }

            Section {
                Toggle("Telegram-ზე შეტყობინების გაგზავნა", isOn: $sendTelegram)
            } footer: {
                if let errorMessage {
                    FormErrorBanner(message: errorMessage)
                        .padding(.top, 4)
                }
            }

            Section {
                SubmitButton(title: service == nil ? "დამატება" : "შენახვა", isLoading: isSubmitting, action: submit)
            }
        }
        .navigationTitle(service == nil ? "დამატებითი მომსახურება" : "მომსახურების რედაქტირება")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("გაუქმება") { dismiss() }
                    .disabled(isSubmitting)
            }
        }
        .interactiveDismissDisabled(isSubmitting)
    }

    /// Fills the other amount from the last edited one: $ = ₾ ÷ rate, ₾ = $ × rate (2 decimals).
    /// A cleared source clears the calculated amount too; without a valid rate nothing changes.
    private func convert() {
        let value = Double.parseMoney(source == .lari ? amount : amountDollar)
        let converted: String
        if let value {
            guard let rate = Double.parseMoney(exchangeRate), rate > 0 else { return }
            let result = source == .lari ? value / rate : value * rate
            converted = PaidAmountFormView.inputText((result * 100).rounded() / 100)
        } else {
            converted = ""
        }
        if source == .lari {
            amountDollar = converted
        } else {
            amount = converted
        }
    }

    private func submit() {
        errorMessage = nil
        fieldErrors = [:]

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        let lari = Double.parseMoney(amount)
        let dollars = Double.parseMoney(amountDollar)
        let rate = Double.parseMoney(exchangeRate)
        let lariTyped = !amount.trimmingCharacters(in: .whitespaces).isEmpty
        let dollarsTyped = !amountDollar.trimmingCharacters(in: .whitespaces).isEmpty

        if trimmedTitle.isEmpty {
            fieldErrors[.title] = "მომსახურების დასახელება სავალდებულოა."
        } else if trimmedTitle.count > 255 {
            fieldErrors[.title] = "დასახელება არ უნდა აღემატებოდეს 255 სიმბოლოს."
        }
        if rate == nil || rate! <= 0 {
            fieldErrors[.exchangeRate] = "მიუთითეთ კურსი — დადებითი რიცხვი (მაგ: 2.70)."
        }
        if !lariTyped && !dollarsTyped {
            fieldErrors[.amount] = "შეავსეთ თანხა ლარში ან დოლარში (ერთი მაინც)."
            fieldErrors[.amountDollar] = "შეავსეთ თანხა ლარში ან დოლარში (ერთი მაინც)."
        }
        if lariTyped && (lari == nil || lari! < 0) {
            fieldErrors[.amount] = "ჩაწერეთ 0 ან დადებითი რიცხვი (მაგ: 1250 ან 1250,50)."
        }
        if dollarsTyped && (dollars == nil || dollars! < 0) {
            fieldErrors[.amountDollar] = "ჩაწერეთ 0 ან დადებითი რიცხვი (მაგ: 1250 ან 1250,50)."
        }
        if trimmedComment.count > 2000 {
            fieldErrors[.comment] = "კომენტარი არ უნდა აღემატებოდეს 2000 სიმბოლოს."
        }
        guard fieldErrors.isEmpty, let rate else { return }

        let request = AdditionalServiceRequest(
            title: trimmedTitle,
            amount: lari,
            amountDollar: dollars,
            exchangeRate: rate,
            serviceDate: DateFormatter.apiDay.string(from: serviceDate),
            comment: trimmedComment,
            sendTelegramNotification: sendTelegram
        )

        isSubmitting = true
        Task {
            defer { isSubmitting = false }
            do {
                let response: ExpenseDetailResponse = try await APIClient.shared.send(Endpoint(
                    method: service == nil ? .post : .put,
                    path: service.map { "admin/expenses/\(expense.id)/additional-services/\($0.id)" } ?? "admin/expenses/\(expense.id)/additional-services",
                    body: request,
                    requiresAuth: true
                ))
                onSaved(response.expense)
                dismiss()
            } catch let error as APIError {
                for (key, message) in error.details ?? [:] {
                    if let field = Field(rawValue: key) {
                        fieldErrors[field] = message
                    }
                }
                if fieldErrors.isEmpty {
                    errorMessage = error.message
                }
            } catch {
                errorMessage = APIError.network.message
            }
        }
    }
}

/// The project the entry is added to or edited (the web's `expenseContextCard` mixin).
struct ExpenseContextSection: View {
    let expense: ExpenseDetail

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(expense.projectName)
                        .font(.headline)
                    Spacer()
                    ExpenseStatusBadge(status: expense.status)
                }
                HStack {
                    Text("ღირებულება: \(expense.finalCost.webMoney())")
                    Spacer()
                    Text("ხარჯი: \(expense.totalExpenses.webMoney())")
                        .foregroundStyle(.red)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}

/// A photo picked for upload: a small preview plus a downscaled JPEG to send.
struct SelectedPhoto: Identifiable {
    let id = UUID()
    let preview: UIImage
    let jpegData: Data

    /// Longest side sent to the server; the backend makes its own 320px thumbnail.
    private static let maxDimension: CGFloat = 2048

    init?(data: Data) {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, Self.maxDimension / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let jpeg = resized.jpegData(compressionQuality: 0.8) else { return nil }
        preview = resized
        jpegData = jpeg
    }
}

extension Double {
    /// Parses a typed amount, accepting both `12.5` and `12,5`. Empty or invalid text is nil.
    static func parseMoney(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: ".")
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }
}
