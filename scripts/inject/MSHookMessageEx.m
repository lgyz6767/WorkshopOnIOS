// 极简 substrate 兼容层：liquidass 只依赖 MSHookMessageEx 一个外部符号，
// 用 ObjC 运行时直接替换方法实现即可，省掉在 app 里塞一整套 CydiaSubstrate。
#import <objc/runtime.h>
#import <objc/message.h>

__attribute__((visibility("default"), used))
void MSHookMessageEx(Class cls, SEL selector, IMP replacement, IMP *result) {
    if (result) *result = NULL;
    if (!cls || !selector || !replacement) return;

    Method method = class_getInstanceMethod(cls, selector);
    if (method) {
        IMP previous = method_setImplementation(method, replacement);
        if (result) *result = previous;
        return;
    }

    // 类里还没这个方法：直接补一个，签名按最常见的对象参数形态。
    class_addMethod(cls, selector, replacement, "@@:");
}
