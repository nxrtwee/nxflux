#pragma once
#import <UIKit/UIKit.h>

// Small UI helpers (ported from kamui-escape's BQUI).

void TXAlert(UIViewController *vc, NSString *title, NSString *message);
void TXConfirm(UIViewController *vc, NSString *title, NSString *message, void (^action)(void));
UIViewController *TXTopViewController(void);

@interface TXBusyView : UIView
+ (instancetype)showInView:(UIView *)view text:(NSString *)text;
- (void)hide;
- (void)setText:(NSString *)text;
@end
