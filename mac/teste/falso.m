// Imita o Roblox: recusa abrir se o semaforo ja existir e anota o link recebido.
#import <Cocoa/Cocoa.h>
#include <semaphore.h>

static void anotar(NSString *texto) {
    NSString *id = NSBundle.mainBundle.bundleIdentifier;
    [texto writeToFile:[@"/tmp/multiblox-teste/" stringByAppendingString:id] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

@interface Falso : NSObject <NSApplicationDelegate>
@end
@implementation Falso
- (void)application:(NSApplication *)app openURLs:(NSArray<NSURL *> *)urls { anotar(urls.firstObject.absoluteString); }
@end

int main(void) {
    if (sem_open("/RobloxPlayerUniq", O_CREAT | O_EXCL, 0644, 1) == SEM_FAILED) { anotar(@"BLOQUEADO"); return 1; }
    Falso *delegado = [Falso new];
    NSApplication.sharedApplication.delegate = delegado;
    [NSApp run];
    return 0;
}
