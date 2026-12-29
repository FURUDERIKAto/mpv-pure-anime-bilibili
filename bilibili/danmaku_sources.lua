-- Loaded inside uosc_danmaku so the picker can reuse its parsers, cache and history.
local utils = require('mp.utils')
local script = mp.get_script_name()

-- Misaka includes the site in the title. Other servers expose a source field.
local function is_bahamut(anime)
    local title = tostring(anime.animeTitle or ''):lower()
    local source = tostring(anime.source or ''):lower()
    if source == '' then
        source = title:match('来源：%s*([%w_]+)') or title:match('from%s+([%w_]+)%s*$')
    end
    return source == 'gamer' or source == 'bahamut'
end

local sites = {
    {id = 'bilibili1', title = '哔哩哔哩', host = 'bilibili.com'},
    {id = 'qq', title = '腾讯视频', host = 'v.qq.com'},
    {id = 'qiyi', title = '爱奇艺', host = 'iqiyi.com'},
    {id = 'youku', title = '优酷', host = 'youku.com'},
    {id = 'imgo', title = '芒果 TV', host = 'mgtv.com'},
    {id = 'bahamut', title = '巴哈姆特动画疯', host = 'ani.gamer.com.tw', filter = is_bahamut},
}

local function command(name, ...)
    return {'script-message-to', script, name, ...}
end

local function site_for(url)
    local host = url:lower():match('^https?://([^/:?#]+)')
    if not host then return end
    if host:match('%.bilivideo%.cn$') or host:match('%.bilivideo%.com$') then return sites[1] end
    for _, site in ipairs(sites) do
        if host == site.host or host:sub(-#site.host - 1) == '.' .. site.host then return site end
    end
end

local function episode_url(url)
    local sn = bahamut_page_sn(url)
    return sn and 'https://ani.gamer.com.tw/animeVideo.php?sn=' .. sn or url
end

-- Soloing a source must never rewrite the user's per-source blocks or delays.
function danmaku_source_visible(url, source)
    return source.data and not source.blocked and
        (not DANMAKU.selected_source or DANMAKU.selected_source == url)
end

local function server_name(server, index, count)
    if server.note and server.note ~= '' then return server.note end
    if count == 1 then return '弹弹play' end
    return server.url:match('://([^/]+)') or '弹幕服务器 ' .. index
end

local function source_title(url, source, servers)
    if not is_protocol(url) then return select(2, utils.split_path(url)) end
    if source.from == 'api_server' then
        if source.label and is_bahamut({animeTitle = source.label}) then
            return '巴哈姆特动画疯 · ' .. source.label:gsub('%s*（来源：.-）', '')
        end
        local name = '弹弹play'
        for i, server in ipairs(servers) do
            if url:find(server.url .. '/api/v2/comment/', 1, true) == 1 then
                name = server_name(server, i, #servers)
                break
            end
        end
        return name .. ' · ' .. (source.label or url:match('/comment/(%d+)') or '已匹配剧集')
    end
    local site = site_for(url)
    local name = site and site.title or url:match('://([^/?#]+)') or '在线弹幕'
    local path = url:match('^https?://[^/]+/([^?#]*)') or ''
    local id = url:match('[?&]sn=(%d+)') or path:match('([^/]+)/?$')
    local part = url:match('[?&]p=(%d+)')
    local label = source.label or (id and id .. (part and ' P' .. part or ''))
    return label and name .. ' · ' .. label or name
end

local function source_rows(path, servers)
    local items, files, seen = {}, {}, {}
    local loaded = 0
    local function add(url, hint, group)
        local source = DANMAKU.sources[url] or {}
        local key = is_protocol(url) and url or normalize(url):lower()
        if seen[key] then return end
        seen[key] = true
        if source.blocked then return end
        if source.data then
            loaded = loaded + 1
            hint = #source.data .. ' 条'
        end
        group[#group + 1] = {
            title = abbr_str(source_title(url, source, servers), 44), hint = hint,
            value = command('pick-danmaku-source', url),
            icon = is_protocol(url) and 'cloud' or 'description',
        }
    end

    for url, source in pairs(DANMAKU.sources) do
        if source.data or (source.from_history and source.from ~= 'api_server') then
            add(url, '已关联', items)
        end
    end
    if site_for(path) then
        add(episode_url(path), '当前视频', items)
    end
    local dir = get_parent_directory(path)
    if dir then
        local filename = mp.get_property('filename/no-ext', ''):lower()
        for _, file in ipairs(utils.readdir(dir, 'files') or {}) do
            local stem, ext = file:lower():match('^(.*)%.(%w+)$')
            if ext == 'xml' or ext == 'json' then
                local same = stem == filename
                add(utils.join_path(dir, file), same and '同名文件' or '本地文件', same and items or files)
            end
        end
    end
    local function by_title(a, b) return a.title < b.title end
    table.sort(items, by_title)
    table.sort(files, by_title)
    for _, item in ipairs(items) do
        local url = item.value[4]
        local source = DANMAKU.sources[url]
        if ENABLED and source and danmaku_source_visible(url, source) and (loaded == 1 or DANMAKU.selected_source) then
            item.icon, item.active = 'check', true
        end
    end
    if loaded > 1 then
        local active = ENABLED and not DANMAKU.selected_source
        items[#items + 1] = {
            title = '合并已加载的弹幕', hint = loaded .. ' 个来源', active = active,
            icon = active and 'check' or 'layers', value = command('pick-danmaku-source'),
        }
    end
    if #files > 0 then
        items[#items + 1] = {title = '同目录弹幕文件', hint = #files .. ' 个', items = files}
    end
    if #items > 0 then items[#items].separator = true end
    return items
end

local function open_sources(reason)
    local path = mp.get_property('path')
    if not path then return show_message('请先播放视频', 2) end
    local servers = get_api_server_list(options.api_server, true)
    local items = source_rows(path, servers)
    DANMAKU.providers = {}
    local function add_provider(id, title, hint, server, filter)
        local cmd = command('search-danmaku-source', id)
        DANMAKU.providers[id] = {id = id, title = title, cmd = cmd, server = server, filter = filter}
        items[#items + 1] = {title = title, hint = hint, icon = 'search', value = cmd}
    end
    for i, server in ipairs(servers) do
        add_provider(tostring(i), server_name(server, i, #servers), '搜索片名', server)
    end
    for _, site in ipairs(sites) do
        add_provider(site.id, site.title, '片名或分集网址', nil, site.filter)
    end
    items[#items].separator = true
    items[#items + 1] = {title = '添加或管理弹幕源', hint = '网址或文件路径', icon = 'add_box',
        value = command('open_add_source_menu')}
    mp.commandv('script-message-to', 'uosc', 'open-menu', utils.format_json({
        type = 'danmaku_sources', title = reason and (reason .. ' · 换源') or '选择弹幕源',
        items = items, search_style = 'on_demand',
    }))
end

local function pick_source(url)
    if not mp.get_property('path') then return end
    local source = url and DANMAKU.sources[url]
    if source and source.blocked then return show_message('请先解除该弹幕源的屏蔽', 3) end
    -- Wait for usable comments before switching away from the current source.
    DANMAKU.comment_request = {url = url, pick = true}
    if not url or (source and source.data) then
        DANMAKU.comment_request.saved = true
        DANMAKU.selected_source = url
        ENABLED = true
        load_danmaku(true)
    elseif url == mp.get_property('path') and site_for(url) == sites[1] then
        show_message('弹幕加载中...', 30)
        load_danmaku_for_bilibili(url)
    elseif not is_protocol(url) and not file_exists(normalize(url)) then
        show_message('找不到弹幕文件，请重新选择', 3)
    else
        add_danmaku_source(url, true)
    end
end

local function search_provider(id, query)
    local provider = DANMAKU.providers and DANMAKU.providers[id]
    if not provider then return end
    if not query then
        local prompt = provider.server and '输入片名' or '片名或分集网址'
        local title = parse_title() or ''
        if provider.filter and title ~= '' and not is_protocol(title) and options.api_server ~= '' then
            return mp.commandv('script-message-to', script, 'search-anime-event', title, id)
        end
        local items = {}
        if title ~= '' then
            items[1] = {title = '搜索「' .. abbr_str(title, 34) .. '」', icon = 'search',
                value = command('search-danmaku-source', id, title)}
        else
            items[1] = {title = '输入片名后按回车', selectable = false, muted = true}
        end
        update_menu_uosc('danmaku_provider', provider.title .. ' · ' .. prompt, items, nil, provider.cmd)
        return
    end
    query = query:match('^%s*(.-)%s*$')
    if query == '' then return end
    if is_protocol(query) then
        local site = site_for(query)
        if not site or site.id ~= id or (id == 'bahamut' and not bahamut_page_sn(query)) then
            return show_message('请输入' .. provider.title .. '的分集网址', 3)
        end
        mp.commandv('script-message-to', script, 'cancel-active-request', 'menu_anime')
        mp.commandv('script-message-to', 'uosc', 'close-menu', 'danmaku_provider')
        mp.commandv('script-message-to', 'uosc', 'close-menu', 'menu_anime')
        return pick_source(episode_url(query))
    end
    if provider.filter and options.api_server == '' then
        return show_message('请配置弹幕服务器，或粘贴动画疯分集网址', 4)
    end
    mp.commandv('script-message-to', script, 'search-anime-event', query, id)
end

mp.register_script_message('open_danmaku_sources', open_sources)
mp.register_script_message('pick-danmaku-source', pick_source)
mp.register_script_message('search-danmaku-source', search_provider)
mp.add_hook('on_unload', 45, function()
    mp.commandv('script-message-to', 'uosc', 'close-menu', 'danmaku_sources')
    mp.commandv('script-message-to', 'uosc', 'close-menu', 'danmaku_provider')
    if DANMAKU.search_provider then
        for _, menu in ipairs({'menu_anime', 'menu_episodes', 'menu_details'}) do
            mp.commandv('script-message-to', 'uosc', 'close-menu', menu)
        end
    end
end)
mp.commandv('script-message-to', 'uosc', 'set-button', 'danmaku_sources', utils.format_json({
    icon = 'forum', tooltip = '选择弹幕源', command = command('open_danmaku_sources'),
}))

return sites
