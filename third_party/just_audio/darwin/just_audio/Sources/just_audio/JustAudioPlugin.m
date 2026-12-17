#import "./include/just_audio/JustAudioPlugin.h"
#import "./include/just_audio/AudioPlayer.h"
#import <AVFoundation/AVFoundation.h>
#include <TargetConditionals.h>

#import "MixEdgeReader.h"

@implementation JustAudioPlugin {
    NSObject<FlutterPluginRegistrar>* _registrar;
    NSMutableDictionary<NSString *, AudioPlayer *> *_players;
    NSMutableDictionary<NSNumber *, MixEdgeReader *> *_reads;
    NSOperationQueue *_workers;
}

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    FlutterMethodChannel* channel = [FlutterMethodChannel
        methodChannelWithName:@"com.ryanheise.just_audio.methods"
              binaryMessenger:[registrar messenger]];
    JustAudioPlugin* instance = [[JustAudioPlugin alloc] initWithRegistrar:registrar];
    [registrar addMethodCallDelegate:instance channel:channel];
}

- (instancetype)initWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    self = [super init];
    NSAssert(self, @"super init cannot be nil");
    _registrar = registrar;
    _players = [[NSMutableDictionary alloc] init];
    _reads = [NSMutableDictionary dictionary];
    _workers = [[NSOperationQueue alloc] init];
    _workers.maxConcurrentOperationCount = 2;
    _workers.qualityOfService = NSQualityOfServiceUtility;
    return self;
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
    //NSLog(@"plugin method: %@", call.method);
    if ([@"readMixEdge" isEqualToString:call.method]) {
        NSNumber *key = call.arguments[@"id"];
        MixEdgeReader *reader = [[MixEdgeReader alloc] init];
        _reads[key] = reader;
        __weak JustAudioPlugin *weakSelf = self;
        [_workers addOperationWithBlock:^{
            @autoreleasepool {
                NSArray *edge = [reader read:call.arguments];
                dispatch_async(dispatch_get_main_queue(), ^{
                    JustAudioPlugin *plugin = weakSelf;
                    if (plugin && plugin->_reads[key] == reader)
                        [plugin->_reads removeObjectForKey:key];
                    result(edge);
                });
            }
        }];
    } else if ([@"cancelMixEdge" isEqualToString:call.method]) {
        [_reads[call.arguments[@"id"]] cancel];
        result(nil);
    } else if ([@"init" isEqualToString:call.method]) {
        NSDictionary *request = (NSDictionary *)call.arguments;
        NSString *playerId = (NSString *)request[@"id"];
        NSDictionary *loadConfiguration = (NSDictionary *)request[@"audioLoadConfiguration"];
        BOOL useLazyPreparation = [((NSNumber *)request[@"useLazyPreparation"]) boolValue];
        if ([_players objectForKey:playerId] != nil) {
            FlutterError *flutterError = [FlutterError errorWithCode:@"error" message:@"Platform player already exists" details:nil];
            result(flutterError);
        } else {
            AudioPlayer* player = [[AudioPlayer alloc] initWithRegistrar:_registrar playerId:playerId loadConfiguration:loadConfiguration useLazyPreparation:useLazyPreparation];
            [_players setValue:player forKey:playerId];
            result(nil);
        }
    } else if ([@"disposePlayer" isEqualToString:call.method]) {
        NSDictionary *request = (NSDictionary *)call.arguments;
        NSString *playerId = request[@"id"];
        [_players[playerId] dispose:NO];
        [_players setValue:nil forKey:playerId];
        result(@{});
    } else if ([@"disposeAllPlayers" isEqualToString:call.method]) {
        for (MixEdgeReader *reader in _reads.allValues) [reader cancel];
        for (NSString *playerId in _players) {
            [_players[playerId] dispose:NO];
        }
        [_players removeAllObjects];
        result(@{});
    } else {
        result(FlutterMethodNotImplemented);
    }
}

- (void)dealloc {
    for (MixEdgeReader *reader in _reads.allValues) [reader cancel];
    for (NSString *playerId in _players) {
        [_players[playerId] dispose:YES];
    }
    [_players removeAllObjects];
}

@end
