import StoreKit
import SwiftUI
import RadarCore

/// A gift to the maker: MindBerries is free, and whoever wants to can give something at the end of Set up.
/// The gifts are in-app purchases that are used up at once; nothing is unlocked by them. Their names and prices
/// come from the App Store. When the store has none (not set up yet, or no network) the line is not there at all.
@MainActor
final class Thanks: ObservableObject {
    struct Gift: Identifiable, Equatable {
        let id: String
        let name: String
        let price: String
    }

    /// The gifts as they are named in App Store Connect, small to large.
    static let ids = ["mindberries.thanks.small", "mindberries.thanks.medium", "mindberries.thanks.large"]

    @Published private(set) var gifts: [Gift] = []
    /// The gift that was given since the page opened.
    @Published private(set) var given: String?
    private var products: [String: Product] = [:]

    /// `-thanks YES` shows three example gifts without the store, for a picture or a test. Giving one costs nothing.
    /// A launch with `-demo` does not ask the store at all, so its pictures and tests do not depend on what a
    /// simulator's store happens to hold; `-thanks STORE` asks it all the same.
    private static var asked: String { UserDefaults.standard.string(forKey: "thanks") ?? "" }
    private static var example: Bool { asked == "YES" }

    func load() async {
        if Self.example {
            gifts = [Gift(id: "1", name: tr("A berry"), price: "€ 1,99"),
                     Gift(id: "2", name: tr("A handful"), price: "€ 4,99"),
                     Gift(id: "3", name: tr("A basket"), price: "€ 9,99")]
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-demo") && Self.asked != "STORE" { return }
        guard let found = try? await Product.products(for: Self.ids), !found.isEmpty else { return }
        let sorted = found.sorted { $0.price < $1.price }
        products = Dictionary(uniqueKeysWithValues: sorted.map { ($0.id, $0) })
        gifts = sorted.map { Gift(id: $0.id, name: $0.displayName, price: $0.displayPrice) }
    }

    /// The store's own sheet asks and confirms; MindBerries only hears how it ended.
    func give(_ gift: Gift, with purchase: PurchaseAction) async {
        guard let product = products[gift.id] else {
            if Self.example { given = gift.id }
            return
        }
        guard let result = try? await purchase(product) else { return }
        if case .success(let checked) = result, case .verified(let done) = checked {
            await done.finish()
            given = gift.id
        }
    }

    /// A gift that was approved later, by a parent for one, arrives here. It is closed so the store does not ask again.
    static func watch() {
        Task.detached {
            for await update in Transaction.updates {
                if case .verified(let done) = update { await done.finish() }
            }
        }
    }
}

/// The line at the end of Set up. Nothing when the store has no gifts. The page it stands on loads them.
struct ThanksWords: View {
    @ObservedObject var thanks: Thanks
    @Environment(\.purchase) private var purchase

    var body: some View {
        if !thanks.gifts.isEmpty {
            JosWords(name: thanks.given == nil ? tr("Thank the maker") : tr("Thank you"),
                     options: thanks.gifts.map { "\($0.name), \($0.price)" },
                     on: Set(thanks.gifts.indices.filter { thanks.gifts[$0].id == thanks.given })) { k in
                let gift = thanks.gifts[k]
                Task { await thanks.give(gift, with: purchase) }
            }
        }
    }
}
