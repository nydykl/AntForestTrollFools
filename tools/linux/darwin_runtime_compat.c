//
// darwin_runtime_compat.c
// 仅用于 Linux 交叉编译（clang + ld64.lld）时补齐 Xcode 工具链自带的 Darwin 运行时符号。
//
// Xcode 的 clang 在生成 @available / API_AVAILABLE 判断时会调用
// ___isPlatformVersionAtLeast，该符号由 libclang_rt.<os>.a 提供。
// Ubuntu 版 clang 不带 Darwin 版 compiler-rt，因此在 Linux 上链接 dylib 会报
//   ld64.lld: error: undefined symbol: ___isPlatformVersionAtLeast
// 这里用 sysctl(kern.osproductversion) 做一个等价实现（返回值语义与 compiler-rt 一致：
// 当前系统版本 >= 请求版本 返回 1，否则返回 0）。
//
// 注意：本文件不参与 macOS/Xcode 构建，避免与 compiler-rt 中的同名符号冲突。
//

#include <stdint.h>
#include <stdio.h>
#include <sys/types.h>
#include <sys/sysctl.h>

#ifndef KERN_OSPRODUCTVERSION
#define KERN_OSPRODUCTVERSION 65
#endif

static int af_runtime_major = -1;
static int af_runtime_minor = 0;
static int af_runtime_subminor = 0;

static void af_load_runtime_version(void) {
    char buffer[64] = {0};
    size_t size = sizeof(buffer) - 1;
    int mib[2] = {CTL_KERN, KERN_OSPRODUCTVERSION};
    int major = 0, minor = 0, subminor = 0;
    if (sysctl(mib, 2, buffer, &size, NULL, 0) == 0) {
        sscanf(buffer, "%d.%d.%d", &major, &minor, &subminor);
    }
    af_runtime_major = major;
    af_runtime_minor = minor;
    af_runtime_subminor = subminor;
}

int32_t __isPlatformVersionAtLeast(uint32_t platform, uint32_t major, uint32_t minor, uint32_t subminor) {
    (void)platform;
    if (af_runtime_major < 0) af_load_runtime_version();
    if (af_runtime_major != (int)major) return af_runtime_major > (int)major ? 1 : 0;
    if (af_runtime_minor != (int)minor) return af_runtime_minor > (int)minor ? 1 : 0;
    return af_runtime_subminor >= (int)subminor ? 1 : 0;
}
