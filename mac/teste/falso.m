// Imita o Roblox: recusa abrir se o semaforo ja existir e anota o link recebido.
#import <Cocoa/Cocoa.h>
#import <Security/Security.h>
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
    // Anota qual chaveiro o macOS daria ao Roblox.
    SecKeychainRef padrao = NULL; char caminho[1024] = ""; UInt32 tamanho = sizeof caminho - 1;
    if (SecKeychainCopyDefault(&padrao) == errSecSuccess) SecKeychainGetPath(padrao, &tamanho, caminho);
    [@(caminho) writeToFile:[NSString stringWithFormat:@"/tmp/multiblox-teste/%@.chaveiro", NSBundle.mainBundle.bundleIdentifier]
                 atomically:YES encoding:NSUTF8StringEncoding error:nil];
    Falso *delegado = [Falso new];
    NSApplication.sharedApplication.delegate = delegado;
    [NSApp run];
    return 0;
}
