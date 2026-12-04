#!/bin/sh
set -eu

source_file="$(dirname "$0")/../antforest/AntForestManager.m"
entry_file="$(dirname "$0")/../PortEntry.m"
header_file="$(dirname "$0")/../antforest/AntForestManager.h"
makefile="$(dirname "$0")/../Makefile"

# 风控保护接口
grep -Fq 'isRiskGuarded' "$header_file"
grep -Fq 'triggerRiskGuardWithReason:' "$header_file"
grep -Fq 'riskGuardStatusText' "$header_file"

# 熔断实现与冷却时长
grep -Fq 'AFRiskGuardCooldownSeconds' "$source_file"
grep -Fq 'afRiskGuardUntil' "$source_file"
grep -Fq 'self.enableCleanOcean = NO;' "$source_file"
grep -Fq 'self.enableAutoOceanTasks = NO;' "$source_file"

# 静默 RPC 统一收口处生效
grep -Fq 'if ([msg containsString:@"af_silent_"] && [self isRiskGuarded])' "$source_file"

# 海洋静默 RPC 入口逐个兜底
grep -Fq -- '-(void)cleanMyOcean{' "$source_file"
grep -Fq -- '-(void)cleanFriendsOcean:(NSString*)uid{' "$source_file"
grep -Fq -- '-(void)queryOceanFriendList {' "$source_file"
grep -Fq -- '-(void)queryOceanTaskListWithForce:(BOOL)force {' "$source_file"

# 拦截回包识别后触发熔断
grep -Fq 'ACCESS_DENIED' "$source_file"
grep -Fq '访问被拒绝' "$source_file"
grep -Fq 'BOOL isDenyReply = isDenyCode || isDenyMemo;' "$source_file"

# 默认关闭 + 冷却期内阻止手动开启
grep -Fq ': NO;' "$entry_file"
grep -Fq 'showRiskGuardAlertForFeature:' "$entry_file"
grep -Fq '仍处于冷却期' "$entry_file"

grep -Fq '$(VERSION).dylib' "$makefile"

echo "✅ All risk guard checks passed successfully!"
