#!/usr/bin/env python3
"""Check every property name Sovereign asks TikTok's models for.

  kvc.py <classdump> <source dir>

A wrong name in valueForKey: does not crash (the helpers catch it), it just
returns nil for ever. That is how the shop filter ran for months without
matching: it asked for openURL on a class that only has url. This lists every
key the source reads and the TikTok classes that really have it.
"""
import glob
import os
import re
import sys

if len(sys.argv) != 3:
    sys.exit(__doc__)
used = {}
for ext in ('*.x', '*.m', 'Settings/*.m'):
    for path in glob.glob(os.path.join(sys.argv[2], ext)):
        for n, line in enumerate(open(path, encoding='utf-8'), 1):
            # innermost calls first, so nested reads are all seen
            for m in re.finditer(r'@"(\w+)"\s*\)|valueForKey:@"(\w+)"', line):
                key = m.group(1) or m.group(2)
                if re.search(r'(sov(Value|String|Bool|Integer)|kv|valueForKey)', line[:m.start() + 12]):
                    used.setdefault(key, set()).add('%s:%d' % (os.path.basename(path), n))
have = {k: [] for k in used}
for line in open(sys.argv[1], encoding='utf-8'):
    cls, _, rest = line.partition(' :')
    if not re.match(r'(AWE|TTK|TTE|IES|PNS|BD|ABTestCodeGen$|UIImageView$)', cls.strip()):
        continue
    members = set(rest.split())
    for k in used:
        if '-' + k in members or '@' + k in members:
            have[k].append(cls)
bad = [k for k in used if not have[k]]
for k in sorted(used):
    owners = [c for c in have[k] if re.search(r'Aweme|Anchor|User|Boost|Music|Video|Statistics|Commerce|Feed', c)] or have[k]
    print('%-4s %-28s %-40s %s' % ('ok' if have[k] else 'BAD', k, ' '.join(sorted(used[k]))[:40], ' '.join(owners[:5])))
print('\n%d keys, %d that no TikTok class has' % (len(used), len(bad)))
