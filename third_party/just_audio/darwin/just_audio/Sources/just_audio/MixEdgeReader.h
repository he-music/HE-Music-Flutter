#import <Foundation/Foundation.h>

@interface MixEdgeReader : NSObject <NSURLSessionDataDelegate>
- (NSArray *)read:(NSDictionary *)args;
- (void)cancel;
@end
