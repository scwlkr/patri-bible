public enum ScriptureCanon {
    public static let protestant66 = [
        "GEN", "EXO", "LEV", "NUM", "DEU", "JOS", "JDG", "RUT", "1SA", "2SA",
        "1KI", "2KI", "1CH", "2CH", "EZR", "NEH", "EST", "JOB", "PSA", "PRO",
        "ECC", "SNG", "ISA", "JER", "LAM", "EZK", "DAN", "HOS", "JOL", "AMO",
        "OBA", "JON", "MIC", "NAM", "HAB", "ZEP", "HAG", "ZEC", "MAL", "MAT",
        "MRK", "LUK", "JHN", "ACT", "ROM", "1CO", "2CO", "GAL", "EPH", "PHP",
        "COL", "1TH", "2TH", "1TI", "2TI", "TIT", "PHM", "HEB", "JAS", "1PE",
        "2PE", "1JN", "2JN", "3JN", "JUD", "REV",
    ]
    public static let catholic73 = Array(protestant66.prefix(16))
        + ["TOB", "JDT", "EST", "1MA", "2MA"]
        + Array(protestant66[17..<22]) + ["WIS", "SIR"]
        + Array(protestant66[22..<25]) + ["BAR"] + Array(protestant66.dropFirst(25))

    public static func bookIDs(for id: String) -> [String]? {
        switch id {
        case "protestant-66": protestant66
        case "catholic-73": catholic73
        default: nil
        }
    }

    public static func oldTestamentCount(for id: String) -> Int? {
        switch id {
        case "protestant-66": 39
        case "catholic-73": 46
        default: nil
        }
    }

    public static func label(for id: String) -> String {
        switch id {
        case "protestant-66": "66-book Protestant canon"
        case "catholic-73": "73-book Catholic canon"
        default: id
        }
    }
}
