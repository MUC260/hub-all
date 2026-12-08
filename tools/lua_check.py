import sys, re, io

def strip_lua(src: str) -> str:
    out = []
    i = 0
    n = len(src)
    state = 'code'
    while i < n:
        ch = src[i]
        nxt = src[i+1] if i+1 < n else ''
        if state == 'code':
            if ch == '-' and nxt == '-':
                if src[i:i+4] == '--[[':
                    j = src.find(']]', i+4)
                    i = (j+2) if j != -1 else n
                    continue
                else:
                    j = src.find('\n', i)
                    i = (j if j != -1 else n)
                    continue
            if ch == '"' or ch == "'":
                q = ch
                out.append(' ')
                i += 1
                while i < n:
                    c = src[i]
                    if c == '\\':
                        i += 2
                        continue
                    if c == q:
                        i += 1
                        break
                    i += 1
                continue
            if src[i:i+2] == '[[' or src[i:i+3] == '[=[':
                j = src.find(']]', i)
                i = (j+2) if j != -1 else n
                continue
            out.append(ch)
            i += 1
        else:
            i += 1
    return ''.join(out)

def check(path):
    src = open(path, encoding='utf-8').read()
    code = strip_lua(src)

    pairs = [('(', ')'), ('[', ']'), ('{', '}')]
    report = []
    ok_all = True
    for op, cl in pairs:
        o = code.count(op)
        c = code.count(cl)
        report.append(f"{op}={o} {cl}={c} {'OK' if o == c else 'MISMATCH'}")
        if o != c:
            ok_all = False

    # 块关键字粗算：for/while 的 do 不额外算一次
    tokens = re.findall(r'\b(function|if|for|while|do|repeat|end|until|then|else|elseif)\b', code)
    depth = 0
    min_depth = 0
    prev = None
    for t in tokens:
        if t in ('function', 'if', 'repeat'):
            depth += 1
        elif t == 'for' or t == 'while':
            depth += 1
            prev = 'forwhile'
            continue
        elif t == 'do':
            if prev == 'forwhile':
                prev = None
            else:
                depth += 1
        elif t == 'end':
            depth -= 1
        elif t == 'until':
            depth -= 1
        if t not in ('then', 'else', 'elseif'):
            if t != 'do':
                prev = None
        if depth < min_depth:
            min_depth = depth
    report.append(f"block_depth_final={depth} min={min_depth} {'OK' if depth == 0 and min_depth >= 0 else 'SUSPECT'}")

    lines = src.count('\n') + 1
    print(f"=== {path}")
    print(f"lines={lines}  " + "  ".join(report))
    return ok_all and depth == 0 and min_depth >= 0

if __name__ == '__main__':
    ok = True
    for p in sys.argv[1:]:
        ok = check(p) and ok
    print("RESULT:", "PASS" if ok else "FAIL")
