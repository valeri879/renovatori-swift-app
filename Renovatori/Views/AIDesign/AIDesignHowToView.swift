import SwiftUI

/// "ℹ️ როგორ გამოვიყენოთ?": the website's step-by-step pictures for a room photo and for a floor plan.
struct AIDesignHowToView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showsPlan = false

    private struct Step: Identifiable {
        let image: String
        let title: LocalizedStringKey
        let text: LocalizedStringKey
        var id: String { image + "\(title)" }
    }

    private let photoSteps = [
        Step(image: "ai-step-upload", title: "ატვირთეთ ფოტო", text: "ოთახის ფოტო გალერეიდან ან JPG ფაილი."),
        Step(image: "ai-step-type-photo", title: "აირჩიეთ „ოთახის ფოტო“", text: "ველში „JPG ფაილის ტიპი“."),
        Step(image: "ai-step-room-style", title: "ოთახი და სტილი", text: "სურვილისამებრ დაწერეთ საკუთარი პრომპტიც — მასალები, ფერები, ავეჯი."),
        Step(image: "ai-step-result-room", title: "გენერაცია", text: "დააჭირეთ „AI დიზაინის გენერაციას“ — მიიღებთ ამავე ოთახის ახალ დიზაინს."),
    ]

    private let planSteps = [
        Step(image: "ai-step-upload", title: "ატვირთეთ გეგმა", text: "PDF ან JPG; PDF-ში აირჩიეთ სასურველი გვერდი."),
        Step(image: "ai-step-type-plan", title: "აირჩიეთ „ბინის გეგმა“", text: "მხოლოდ JPG-ისთვის, ველში „JPG ფაილის ტიპი“."),
        Step(image: "ai-step-crop", title: "არე — თუ საჭიროა", text: "ავტომატურად გამოიყენება მთლიანი გეგმა. ლეგენდის მოსაჭრელად მონიშნეთ სასურველი არე."),
        Step(image: "ai-step-style", title: "აირჩიეთ სტილი", text: "ოთახის არჩევა საჭირო არ არის."),
        Step(image: "ai-step-result-flat", title: "გენერაცია", text: "დააჭირეთ „AI დიზაინის გენერაციას“ — მიიღებთ მთლიან ბინას ზემოდან."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("ფაილის ტიპი", selection: $showsPlan) {
                        Text("📷 ოთახის ფოტო").tag(false)
                        Text("📐 ბინის გეგმა").tag(true)
                    }
                    .pickerStyle(.segmented)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Array((showsPlan ? planSteps : photoSteps).enumerated()), id: \.element.id) { index, step in
                            stepCard(number: index + 1, step: step)
                        }
                    }

                    if !showsPlan {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(resource: "ai-how-to-photo")
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 320)
                                .accessibilityLabel("კარგი ფოტო: ოთახი პირდაპირ და მთლიანად")
                            Text("**რჩევა:** გადაიღეთ დღის შუქზე, პირდაპირ და ისე, რომ ოთახის რაც შეიძლება დიდი ნაწილი ჩანდეს.")
                                .font(.subheadline)
                        }
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        bullet("ყოველი გენერაცია ხარჯავს ერთ გენერაციას თქვენი ლიმიტიდან; ჩავარდნილი გენერაცია ლიმიტს უბრუნდება.")
                        bullet("გენერაციას შეიძლება რამდენიმე წუთი დასჭირდეს — შეგიძლიათ დახუროთ აპი და მოგვიანებით დაბრუნდეთ.")
                        bullet("ყველა შედეგი ინახება „ჩემ AI პროექტებში“.")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("როგორ გამოვიყენოთ?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("დახურვა") { dismiss() }
                }
            }
        }
    }

    private func stepCard(number: Int, step: Step) -> some View {
        VStack(spacing: 6) {
            Text("\(number)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor, in: Circle())
            Image(resource: step.image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 110)
                .accessibilityHidden(true)
            Text(step.title)
                .font(.footnote.bold())
                .multilineTextAlignment(.center)
            Text(step.text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(8)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    private func bullet(_ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•")
            Text(text)
        }
    }
}

#Preview {
    AIDesignHowToView()
}
