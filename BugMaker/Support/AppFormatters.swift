import Foundation

enum AppFormatters {
    static let shortDateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}

extension Double {
    var percentageText: String {
        "\(Int((self * 100).rounded()))%"
    }
}
