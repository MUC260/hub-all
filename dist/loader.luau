--[[
    loader.luau  —  Hub-All 多源加载器
    ══════════════════════════════════════════════════════════════════
    用法（任选其一）：

      1) 直接执行本文件
      2) 粘这一行：
         loadstring(game:HttpGet("https://is.gd/mb8bqA", true))()

    行为：
      · 按 SOURCES 顺序尝试，拿到 >4KB 的正文就编译执行
      · 某个源超时 / 404 / 编译失败，自动换下一个
      · 全部失败才 warn，不会静默什么都不做

    换版本：改 dist/Hub-All.luau → 重新上传 → 把新短链插到 SOURCES 第一行。
]]

local SOURCES = {
    "https://is.gd/mb8bqA",                          -- → paste.c-net.org（直链）
    "https://tinyurl.com/2xrguw8a",                  -- → paste.c-net.org（备用短链）
    "https://is.gd/rM3M6K",                          -- → dpaste.com（备用源）
    "https://paste.c-net.org/JerkingBenedict",       -- 原始直链
    "https://dpaste.com/63Z7FG8F7.txt",              -- 原始直链
}

local MIN_BYTES = 4096

local function fetch(url)
    local ok, body = pcall(function()
        return game:HttpGet(url, true)
    end)
    if not ok then
        -- 有些 executor 不认第二个参数
        ok, body = pcall(function()
            return game:HttpGet(url)
        end)
    end
    if ok and type(body) == "string" then return body end
    return nil, tostring(body)
end

local lastErr = "no source tried"

for i, url in ipairs(SOURCES) do
    local body, err = fetch(url)
    if body and #body >= MIN_BYTES then
        local fn, cerr = loadstring(body)
        if fn then
            local ok, rerr = pcall(fn)
            if ok then
                return  -- 成功
            end
            lastErr = "runtime: " .. tostring(rerr)
        else
            lastErr = "compile: " .. tostring(cerr)
        end
    else
        lastErr = "fetch: " .. tostring(err or ("body too short (" .. tostring(body and #body or 0) .. "B)"))
    end
    warn(string.format("[loader] source #%d failed — %s", i, lastErr))
end

warn("[loader] 全部源失败，最后一次错误：" .. lastErr)
