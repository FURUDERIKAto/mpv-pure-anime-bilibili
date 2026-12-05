-- bilibili_playlist.lua
-- 自动将 B站 选集（分P视频 / UP主视频合集 ugc_season / 番剧剧集）同步至 mpv 播放列表，
-- 保持当前视频无中断播放，支持“上一个 / 下一个”、自动连播及 uosc 中文选集列表。
-- License: MIT

local mp = require("mp")
local msg = require("mp.msg")
local utils = require("mp.utils")
local opt = require("mp.options")

local options = {
    enabled = true,
    -- 可选 Cookie 路径（自动尝试 mpv 配置目录与 mpv.exe 同目录下的 mpv-handler/cookies）
    cookie_file = "~~/mpv-handler/cookies/www.bilibili.com.txt",
}
opt.read_options(options, "bilibili_playlist")

local USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

local function file_exists(path)
    if not path or path == "" then
        return false
    end
    local info = utils.file_info(path)
    return info ~= nil and info.is_file
end

local function resolve_cookie_file()
    local candidates = {
        options.cookie_file,
        "~~exe_dir/mpv-handler/cookies/www.bilibili.com.txt",
    }
    for _, raw in ipairs(candidates) do
        if raw and raw ~= "" then
            local expanded = mp.command_native({ "expand-path", raw })
            if file_exists(expanded) then
                return expanded
            end
        end
    end
    return nil
end

local function sanitize_title(s)
    if not s or s == "" then
        return "Untitled"
    end
    return tostring(s):gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
end

local function build_m3u(entries)
    local lines = { "#EXTM3U" }
    for _, item in ipairs(entries) do
        table.insert(lines, "#EXTINF:-1," .. sanitize_title(item.title))
        table.insert(lines, item.url)
    end
    return table.concat(lines, "\n") .. "\n"
end

local function fetch_json_async(url, referer, callback)
    local args = {
        "curl",
        "-L",
        "-s",
        "--compressed",
        "--max-time", "10",
        "--user-agent", USER_AGENT,
        "-H", "Referer: " .. (referer or "https://www.bilibili.com/"),
    }
    local cookie_path = resolve_cookie_file()
    if cookie_path then
        table.insert(args, "-b")
        table.insert(args, cookie_path)
    end
    table.insert(args, url)

    mp.command_native_async({
        name = "subprocess",
        playback_only = false,
        capture_stdout = true,
        capture_stderr = true,
        args = args,
    }, function(success, res, err)
        if not success or not res or res.status ~= 0 or not res.stdout or res.stdout == "" then
            msg.warn("Bilibili 选集 API 请求失败: " .. tostring(err or (res and res.stderr) or "unknown"))
            callback(nil)
            return
        end
        local data = utils.parse_json(res.stdout)
        if not data then
            msg.warn("Bilibili 选集 JSON 解析失败")
            callback(nil)
            return
        end
        callback(data)
    end)
end

local function is_chinese_ui()
    local slang = (mp.get_property("slang") or ""):lower()
    if slang == "" then
        return true
    end
    local first = slang:match("^([^,]+)") or ""
    return first:find("zh") ~= nil or first:find("ch") ~= nil or first == "sc" or first == "tc"
end

local function apply_playlist(original_path, items, cur_idx, label_zh, label_en)
    if not items or #items <= 1 then
        return
    end
    if mp.get_property("path") ~= original_path then
        return
    end
    if mp.get_property_number("playlist-count", 0) ~= 1 then
        return
    end

    if not cur_idx or cur_idx < 1 or cur_idx > #items then
        cur_idx = 1
    end

    local before = {}
    local after = {}
    for i = 1, #items do
        if i < cur_idx then
            table.insert(before, items[i])
        elseif i > cur_idx then
            table.insert(after, items[i])
        end
    end

    if #after > 0 then
        mp.command_native({ "loadlist", "memory://" .. build_m3u(after), "append" })
    end

    if #before > 0 then
        local start_idx = mp.get_property_number("playlist-count", 1)
        mp.command_native({ "loadlist", "memory://" .. build_m3u(before), "append" })
        for i = 0, #before - 1 do
            mp.commandv("playlist-move", start_idx + i, i)
        end
    end

    local info_text
    if is_chinese_ui() then
        info_text = string.format("已载入 B站%s：共 %d 集（当前第 %d 集）", label_zh or "选集", #items, cur_idx)
    else
        info_text = string.format("Loaded Bilibili %s: %d episodes (current #%d)", label_en or "playlist", #items, cur_idx)
    end
    msg.info(info_text)
    mp.osd_message(info_text, 3)
end

local function handle_video_url(original_path, bvid, aid, cur_p)
    local api_url
    if bvid then
        api_url = "https://api.bilibili.com/x/web-interface/view?bvid=" .. bvid
    else
        api_url = "https://api.bilibili.com/x/web-interface/view?aid=" .. aid
    end

    fetch_json_async(api_url, original_path, function(json)
        if not json or json.code ~= 0 or not json.data then
            return
        end
        local data = json.data
        local real_bvid = data.bvid or bvid
        local items = {}
        local cur_idx = nil

        -- 1. 优先检测 UP主视频合集 (ugc_season)
        if data.ugc_season and type(data.ugc_season.sections) == "table" then
            for _, sec in ipairs(data.ugc_season.sections) do
                if type(sec.episodes) == "table" then
                    for _, ep in ipairs(sec.episodes) do
                        local ep_bvid = ep.bvid
                        local ep_title = ep.title or (ep.arc and ep.arc.title) or ep_bvid
                        if ep_bvid then
                            if type(ep.pages) == "table" and #ep.pages > 1 then
                                for _, pg in ipairs(ep.pages) do
                                    local pnum = tonumber(pg.page) or 1
                                    local ptitle = pg.part and pg.part ~= ""
                                        and (ep_title .. " - P" .. pnum .. " " .. pg.part)
                                        or (ep_title .. " - P" .. pnum)
                                    table.insert(items, {
                                        url = string.format("https://www.bilibili.com/video/%s/?p=%d", ep_bvid, pnum),
                                        title = ptitle,
                                    })
                                    if ep_bvid == real_bvid and pnum == cur_p then
                                        cur_idx = #items
                                    end
                                end
                            else
                                local pnum = (ep.page and tonumber(ep.page.page)) or 1
                                local ep_url = pnum > 1
                                    and string.format("https://www.bilibili.com/video/%s/?p=%d", ep_bvid, pnum)
                                    or string.format("https://www.bilibili.com/video/%s/", ep_bvid)
                                table.insert(items, {
                                    url = ep_url,
                                    title = ep_title,
                                })
                                if ep_bvid == real_bvid and (cur_idx == nil or pnum == cur_p) then
                                    cur_idx = #items
                                end
                            end
                        end
                    end
                end
            end

            if #items > 1 and cur_idx ~= nil then
                local title = data.ugc_season.title
                local label_zh = (title and title ~= "") and ("合集「" .. title .. "」") or "合集"
                local label_en = (title and title ~= "") and ('collection "' .. title .. '"') or "collection"
                apply_playlist(original_path, items, cur_idx, label_zh, label_en)
                return
            end
        end

        -- 2. 检测同一视频的多分P选集 (data.pages)
        if type(data.pages) == "table" and #data.pages > 1 and real_bvid then
            items = {}
            cur_idx = nil
            for _, pg in ipairs(data.pages) do
                local pnum = tonumber(pg.page) or (#items + 1)
                local part_title = (pg.part and pg.part ~= "") and ("P" .. pnum .. " " .. pg.part) or ("P" .. pnum)
                table.insert(items, {
                    url = string.format("https://www.bilibili.com/video/%s/?p=%d", real_bvid, pnum),
                    title = part_title,
                })
                if pnum == cur_p then
                    cur_idx = #items
                end
            end
            apply_playlist(original_path, items, cur_idx or 1, "分P选集", "multi-part playlist")
        end
    end)
end

local function handle_bangumi_url(original_path, ep_id, ss_id)
    local api_url
    if ep_id then
        api_url = "https://api.bilibili.com/pgc/view/web/season?ep_id=" .. ep_id
    else
        api_url = "https://api.bilibili.com/pgc/view/web/season?season_id=" .. ss_id
    end

    fetch_json_async(api_url, original_path, function(json)
        if not json or json.code ~= 0 or not json.result then
            return
        end
        local res = json.result
        if type(res.episodes) ~= "table" or #res.episodes <= 1 then
            return
        end

        local items = {}
        local cur_idx = nil
        for _, ep in ipairs(res.episodes) do
            local eid = tostring(ep.id or "")
            if eid ~= "" then
                local title = ep.share_copy
                if not title or title == "" then
                    local t = tostring(ep.title or "")
                    local lt = tostring(ep.long_title or "")
                    title = lt ~= "" and (t .. " " .. lt) or t
                end
                table.insert(items, {
                    url = "https://www.bilibili.com/bangumi/play/ep" .. eid,
                    title = title,
                })
                if ep_id and eid == tostring(ep_id) then
                    cur_idx = #items
                end
            end
        end

        if ep_id and not cur_idx then
            return
        end

        local label_zh = (res.title and res.title ~= "") and ("番剧「" .. res.title .. "」") or "番剧选集"
        local label_en = (res.title and res.title ~= "") and ('bangumi "' .. res.title .. '"') or "bangumi"
        apply_playlist(original_path, items, cur_idx or 1, label_zh, label_en)
    end)
end

local function on_start_file()
    if not options.enabled then
        return
    end
    local path = mp.get_property("path")
    if not path or not path:find("^https?://") then
        return
    end
    if not path:find("bilibili%.com") then
        return
    end
    if mp.get_property_number("playlist-count", 0) ~= 1 then
        return
    end

    local ep_id = path:match("/bangumi/play/ep(%d+)")
    local ss_id = path:match("/bangumi/play/ss(%d+)")
    if ep_id or ss_id then
        handle_bangumi_url(path, ep_id, ss_id)
        return
    end

    local bvid = path:match("/video/(BV[%w]+)") or path:match("[?&]bvid=(BV[%w]+)")
    local aid = path:match("/video/av(%d+)")
    if bvid or aid then
        local cur_p = tonumber(path:match("[?&]p=(%d+)")) or 1
        handle_video_url(path, bvid, aid, cur_p)
    end
end

mp.register_event("start-file", on_start_file)
