// Шимы для ОС старше 10.8: литералы/индексация коллекций (arr[i], dict[key]) в Foundation появились только в 10.8.
// Раньше их добавляла libarclite, которой в новых Xcode нет — добавляем недостающие методы сами при запуске.
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static id ymArrayAt(id self, SEL _cmd, NSUInteger i) { return [self objectAtIndex:i]; }
static id ymDictGet(id self, SEL _cmd, id key) { return [self objectForKey:key]; }
static void ymMArraySet(id self, SEL _cmd, id obj, NSUInteger i) {
    if (i == [self count]) [self addObject:obj]; else [self replaceObjectAtIndex:i withObject:obj];
}
static void ymMDictSet(id self, SEL _cmd, id obj, id key) {
    if (obj) [self setObject:obj forKey:key]; else [self removeObjectForKey:key];
}

static void YMAddIfMissing(Class c, SEL s, IMP imp, const char *types) {
    if (![c instancesRespondToSelector:s]) class_addMethod(c, s, imp, types);
}

__attribute__((constructor)) static void YMInstallCompatShims(void) {
    YMAddIfMissing([NSArray class], @selector(objectAtIndexedSubscript:), (IMP)ymArrayAt, "@@:Q");
    YMAddIfMissing([NSDictionary class], @selector(objectForKeyedSubscript:), (IMP)ymDictGet, "@@:@");
    YMAddIfMissing([NSMutableArray class], @selector(setObject:atIndexedSubscript:), (IMP)ymMArraySet, "v@:@Q");
    YMAddIfMissing([NSMutableDictionary class], @selector(setObject:forKeyedSubscript:), (IMP)ymMDictSet, "v@:@@");
}
