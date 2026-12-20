//
//  LlamaBridge.h
//  言有物 · 本地推理桥接层（C 接口，供 Swift 通过桥接头调用）
//
//  设计上与 Android 版 jni/warframe_jni.c 一一对应：
//    - yyw_engine_create  ≈ nativeInit
//    - yyw_engine_generate≈ nativeGenerate（同步阻塞，逐 token 回调字节片段）
//    - yyw_engine_abort   ≈ nativeAbort
//    - yyw_engine_free    ≈ nativeFree
//  未编入 llama.cpp（没有运行 scripts/setup_engine.sh）时，本文件仍可编译：
//  yyw_engine_has_llama() 返回 0，create 返回 NULL 并给出可读的 last_error，
//  方便只调界面 / 用模拟器预览 UI。
//

#ifndef YYW_LLAMA_BRIDGE_H
#define YYW_LLAMA_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 不透明引擎句柄（一个句柄 = 一份已加载的模型 + 上下文）
typedef struct yyw_engine yyw_engine;

/// 逐 token 回调：bytes/len 是一个 token 对应的原始 UTF-8 字节片段（可能从多字节字符中间截断，由 Swift 侧拼装解码）
typedef void (*yyw_token_cb)(const void *bytes, size_t len, void *ctx);

/// 当前线程最近一次失败原因（生命周期：直到本线程下次调用桥接函数）
const char *yyw_engine_last_error(void);

/// 是否已把 llama.cpp 编进 App（1 = 完整引擎，0 = 占位实现）
int32_t yyw_engine_has_llama(void);

/// 加载模型并创建上下文。n_ctx=4096, n_batch=512。失败返回 NULL，原因见 yyw_engine_last_error()。
yyw_engine *yyw_engine_create(const char *model_path, int32_t n_ctx, int32_t n_threads, int32_t n_batch);

/// 释放模型与上下文（会等待正在进行的生成返回后再调用最安全）
void yyw_engine_free(yyw_engine *eng);

/// 请求中断正在进行的生成（可从任意线程调用）
void yyw_engine_abort(yyw_engine *eng);

/// 同步生成。返回值与 Android 版 nativeGenerate 一致：
///   >= 0：生成的 token 数（被 abort 打断时返回已生成数量）
///   -1  ：参数 / 分词 / 解码错误
///   -2  ：prompt 超出上下文长度
///   -3  ：内存不足
/// 其它负值（-10）表示未集成 llama.cpp。
int32_t yyw_engine_generate(yyw_engine *eng,
                            const void *prompt_utf8,
                            int32_t prompt_len,
                            int32_t max_tokens,
                            yyw_token_cb cb,
                            void *cb_ctx);

#ifdef __cplusplus
}
#endif

#endif /* YYW_LLAMA_BRIDGE_H */
