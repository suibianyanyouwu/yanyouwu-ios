//
//  LlamaBridge.cpp
//  言有物 · llama.cpp 推理桥接（C++）
//
//  与 Android 版 android-apk/jni/warframe_jni.c 的 nativeInit / nativeGenerate /
//  nativeAbort / nativeFree 实现保持同一套 llama.cpp 调用（2026-11 版 API，支持 qwen35 架构）：
//    llama_model_load_from_file + llama_init_from_model + llama_tokenize +
//    llama_memory_clear + llama_batch_get_one + llama_decode +
//    llama_sampler_chain(top_k=40, top_p=0.9, temp=0.2, dist seed=42)
//  采样参数与 Android 端完全一致，保证同一模型在两端的输出风格一致。
//

#include "LlamaBridge.h"

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>

#if __has_include("llama.h")
#define YYW_HAS_LLAMA 1
#include "llama.h"
#else
#define YYW_HAS_LLAMA 0
#endif

struct yyw_engine {
#if YYW_HAS_LLAMA
    struct llama_model *model = nullptr;
    struct llama_context *ctx = nullptr;
    const struct llama_vocab *vocab = nullptr;
#endif
    int32_t n_ctx = 0;
    int32_t n_batch = 512;
    std::atomic<int> abort_flag{0};
};

// 最近一次错误按线程保存，避免跨线程读写竞争
static thread_local std::string g_last_error;

extern "C" const char *yyw_engine_last_error(void) {
    return g_last_error.c_str();
}

extern "C" int32_t yyw_engine_has_llama(void) {
    return YYW_HAS_LLAMA;
}

extern "C" yyw_engine *yyw_engine_create(const char *model_path, int32_t n_ctx, int32_t n_threads, int32_t n_batch) {
#if YYW_HAS_LLAMA
    if (model_path == nullptr || model_path[0] == '\0') {
        g_last_error = "模型路径为空";
        return nullptr;
    }

    llama_backend_init();

    struct llama_model_params mp = llama_model_default_params();
    // 与 Android 端一致：纯 CPU 推理（A 系列芯片 6 线程跑 0.8B~2B 足够，且不受 GPU 显存限制）
    mp.n_gpu_layers = 0;
    mp.load_mode = LLAMA_LOAD_MODE_MMAP;

    struct llama_model *model = llama_model_load_from_file(model_path, mp);
    if (model == nullptr) {
        g_last_error = "llama_model_load_from_file failed";
        return nullptr;
    }

    struct llama_context_params cp = llama_context_default_params();
    cp.n_ctx = (uint32_t) (n_ctx > 0 ? n_ctx : 4096);
    cp.n_batch = (uint32_t) (n_batch > 0 ? n_batch : 512);
    cp.n_ubatch = (uint32_t) (n_batch > 0 ? n_batch : 512);
    cp.n_threads = n_threads > 0 ? n_threads : 4;
    cp.n_threads_batch = n_threads > 0 ? n_threads : 4;

    struct llama_context *ctx = llama_init_from_model(model, cp);
    if (ctx == nullptr) {
        g_last_error = "llama_init_from_model failed";
        llama_model_free(model);
        return nullptr;
    }

    yyw_engine *eng = new yyw_engine();
    eng->model = model;
    eng->ctx = ctx;
    eng->vocab = llama_model_get_vocab(model);
    eng->n_ctx = n_ctx > 0 ? n_ctx : 4096;
    eng->n_batch = n_batch > 0 ? n_batch : 512;
    eng->abort_flag.store(0);
    return eng;
#else
    (void) model_path;
    (void) n_ctx;
    (void) n_threads;
    (void) n_batch;
    g_last_error = "未集成 llama.cpp 引擎：请先在 Mac 上运行 scripts/setup_engine.sh 并重新编译";
    return nullptr;
#endif
}

extern "C" void yyw_engine_free(yyw_engine *eng) {
    if (eng == nullptr) return;
#if YYW_HAS_LLAMA
    if (eng->ctx != nullptr) llama_free(eng->ctx);
    if (eng->model != nullptr) llama_model_free(eng->model);
#endif
    delete eng;
}

extern "C" void yyw_engine_abort(yyw_engine *eng) {
    if (eng == nullptr) return;
    eng->abort_flag.store(1);
}

extern "C" int32_t yyw_engine_generate(yyw_engine *eng,
                                       const void *prompt_utf8,
                                       int32_t prompt_len,
                                       int32_t max_tokens,
                                       yyw_token_cb cb,
                                       void *cb_ctx) {
#if YYW_HAS_LLAMA
    if (eng == nullptr || prompt_utf8 == nullptr || prompt_len <= 0 || cb == nullptr) return -1;

    // 与 JNI 一致：每次生成开始重置中断标志
    eng->abort_flag.store(0);

    const char *pbytes = (const char *) prompt_utf8;
    int32_t need = llama_tokenize(eng->vocab, pbytes, prompt_len, nullptr, 0, false, true);
    if (need < 0) need = -need;
    if (need <= 0 || need > eng->n_ctx - 16) {
        g_last_error = "prompt too long";
        return -2;
    }

    std::vector<llama_token> toks((size_t) need);
    int32_t got = llama_tokenize(eng->vocab, pbytes, prompt_len, toks.data(), need, false, true);
    if (got <= 0) {
        g_last_error = "llama_tokenize failed";
        return -1;
    }

    // 新版 llama.cpp（2026）将 llama_kv_self_clear 重命名为 llama_memory_clear
    llama_memory_clear(llama_get_memory(eng->ctx), true);

    for (int32_t pos = 0; pos < got; pos += eng->n_batch) {
        int32_t cnt = got - pos;
        if (cnt > eng->n_batch) cnt = eng->n_batch;
        struct llama_batch batch = llama_batch_get_one(toks.data() + pos, cnt);
        if (llama_decode(eng->ctx, batch) != 0) {
            g_last_error = "prompt decode failed";
            return -1;
        }
    }

    struct llama_sampler *smpl = nullptr;
    {
        struct llama_sampler_chain_params sp = llama_sampler_chain_default_params();
        sp.no_perf = true;
        smpl = llama_sampler_chain_init(sp);
        llama_sampler_chain_add(smpl, llama_sampler_init_top_k(40));
        llama_sampler_chain_add(smpl, llama_sampler_init_top_p(0.9f, 1));
        llama_sampler_chain_add(smpl, llama_sampler_init_temp(0.2f));
        llama_sampler_chain_add(smpl, llama_sampler_init_dist(42));
    }

    int generated = 0;
    char stackbuf[512];
    for (int i = 0; i < max_tokens; i++) {
        if (eng->abort_flag.load() != 0) break;

        llama_token id = llama_sampler_sample(smpl, eng->ctx, -1);
        if (llama_vocab_is_eog(eng->vocab, id)) break;

        char *buf = stackbuf;
        int32_t pn = llama_token_to_piece(eng->vocab, id, buf, (int32_t) sizeof(stackbuf), 0, false);
        if (pn < 0) {
            buf = (char *) malloc((size_t) (-pn));
            if (buf == nullptr) break;
            pn = llama_token_to_piece(eng->vocab, id, buf, -pn, 0, false);
        }
        if (pn > 0) {
            cb(buf, (size_t) pn, cb_ctx);
        }
        if (buf != stackbuf) free(buf);
        generated++;

        struct llama_batch batch = llama_batch_get_one(&id, 1);
        if (llama_decode(eng->ctx, batch) != 0) {
            g_last_error = "token decode failed";
            break;
        }
    }
    llama_sampler_free(smpl);
    return generated;
#else
    (void) eng;
    (void) prompt_utf8;
    (void) prompt_len;
    (void) max_tokens;
    (void) cb;
    (void) cb_ctx;
    g_last_error = "未集成 llama.cpp 引擎";
    return -10;
#endif
}
