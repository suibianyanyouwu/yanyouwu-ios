//
//  Tokenizer.swift
//  与 Android 版 Engine.tokenize 一致的分词：连续汉字切成二元组（bigram），英文/数字按单词切；
//  以及检索时忽略的停用词表。
//

import Foundation

enum Tokenizer {
    /// 与 Engine.STOP_TOKENS 一致
    static let stopTokens: Set<String> = [
        "怎么", "什么", "哪些", "哪个", "如何", "请问", "告诉", "一下", "可以", "为什么",
        "多少", "是不", "不是", "这个", "那个", "有没", "没有", "的话", "时候", "需要",
        "the", "a", "an", "is", "are", "was", "to", "of", "in", "on", "and", "or",
        "how", "what", "which", "who", "when", "where", "why", "do", "does", "for", "with"
    ]

    private static let regex = try! NSRegularExpression(
        pattern: "[\\u3400-\\u4dbf\\u4e00-\\u9fff]+|[a-z0-9]+(?:[._\\-][a-z0-9]+)*"
    )

    static func tokenize(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let lower = text.lowercased()
        let ns = lower as NSString
        var out: [String] = []
        let matches = regex.matches(in: lower, range: NSRange(location: 0, length: ns.length))
        for m in matches {
            let g = ns.substring(with: m.range)
            let scalars = Array(g.unicodeScalars)
            guard let first = scalars.first else { continue }
            let v = first.value
            if (v >= 0x4e00 && v <= 0x9fff) || (v >= 0x3400 && v <= 0x4dbf) {
                if scalars.count == 1 {
                    out.append(g)
                } else {
                    for i in 0..<(scalars.count - 1) {
                        out.append(String(String.UnicodeScalarView(scalars[i...i + 1])))
                    }
                }
            } else {
                out.append(g)
            }
        }
        return out
    }
}
