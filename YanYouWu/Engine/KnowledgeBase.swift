//
//  KnowledgeBase.swift
//  只读 SQLite 知识库访问层（对应 Android 版 warframe_jni.c 的 nativeKbOpen / nativeKbRows / nativeKbFts / nativeKbChunk2）
//
//  · 使用系统自带的 libsqlite3（iOS 11+ 内置 FTS5），只读打开内置的 kb.sqlite（约 534 MB），无需拷贝解压；
//  · 所有访问都串行在私有队列上，生成回答（引擎线程）和浏览图书馆（界面异步任务）可以并发调用。
//

import Foundation
import SQLite3

/// sqlite3_bind_text 的 TRANSIENT 标记：让 SQLite 自己拷贝字符串
private let yywSQLiteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum EngineError: LocalizedError {
    case kbOpen(String)
    case modelLoadFailed(String)
    case modelMissing(String)
    case notReady

    var errorDescription: String? {
        switch self {
        case .kbOpen(let msg): return "无法打开知识库：\(msg)"
        case .modelLoadFailed(let msg): return "本地模型加载失败：\(msg)"
        case .modelMissing(let name): return "应用包内缺少 \(name)"
        case .notReady: return "引擎尚未就绪"
        }
    }
}

final class KnowledgeBase: @unchecked Sendable {
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.yanyouwu.kb")
    private var closed = false

    init(path: String) throws {
        var handle: OpaquePointer?
        let rc = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard rc == SQLITE_OK, let opened = handle else {
            let msg = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "SQLite 打开失败（code \(rc)）"
            if let handle { sqlite3_close(handle) }
            throw EngineError.kbOpen(msg)
        }
        sqlite3_busy_timeout(opened, 5000)
        self.db = opened
    }

    deinit {
        if let db, !closed {
            sqlite3_close(db)
        }
    }

    /// 通用只读查询：每行返回各列文本（NULL → 空串）；出错返回 nil。
    func rows(_ sql: String, bind: [String] = []) -> [[String]]? {
        queue.sync {
            guard let db, !closed else { return nil }
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let st = stmt else { return nil }
            defer { sqlite3_finalize(st) }
            for (i, v) in bind.enumerated() {
                sqlite3_bind_text(st, Int32(i + 1), v, -1, yywSQLiteTransient)
            }
            var out: [[String]] = []
            while sqlite3_step(st) == SQLITE_ROW {
                let n = sqlite3_column_count(st)
                var row: [String] = []
                row.reserveCapacity(Int(n))
                for c in 0..<n {
                    if let p = sqlite3_column_text(st, c) {
                        row.append(String(cString: p))
                    } else {
                        row.append("")
                    }
                }
                out.append(row)
            }
            return out
        }
    }

    /// FTS5 全文检索：返回按 bm25 排序的 chunk id 列表（对应 nativeKbFts）
    func ftsSearch(expr: String, limit: Int) -> [Int] {
        queue.sync {
            guard let db, !closed else { return [] }
            let sql = "SELECT rowid FROM fts WHERE fts MATCH ? ORDER BY bm25(fts) LIMIT ?"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let st = stmt else { return [] }
            defer { sqlite3_finalize(st) }
            sqlite3_bind_text(st, 1, expr, -1, yywSQLiteTransient)
            sqlite3_bind_int(st, 2, Int32(limit))
            var ids: [Int] = []
            while sqlite3_step(st) == SQLITE_ROW {
                ids.append(Int(sqlite3_column_int64(st, 0)))
            }
            return ids
        }
    }

    /// 按 chunk id 取（所属词条, 分块全文）（对应 nativeKbChunk2）
    func chunk(id: Int) -> (page: String, text: String)? {
        queue.sync {
            guard let db, !closed else { return nil }
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT page, text FROM chunks WHERE id = ?", -1, &stmt, nil) == SQLITE_OK, let st = stmt else { return nil }
            defer { sqlite3_finalize(st) }
            sqlite3_bind_int64(st, 1, Int64(id))
            guard sqlite3_step(st) == SQLITE_ROW,
                  let p = sqlite3_column_text(st, 0),
                  let t = sqlite3_column_text(st, 1) else { return nil }
            return (String(cString: p), String(cString: t))
        }
    }

    func close() {
        queue.sync {
            guard let db, !closed else { return }
            sqlite3_close(db)
            self.db = nil
            closed = true
        }
    }
}
