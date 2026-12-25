#pragma once
#import <Foundation/Foundation.h>
#include "Preview.h"
namespace warp::demo {
Audio openClip(NSURL* url,double suggestedTempo,NSError** error);
bool exportPlan(const Plan& plan,NSURL* url,NSError** error);
bool sameFile(NSURL* a,NSURL* b);
} // namespace warp::demo
