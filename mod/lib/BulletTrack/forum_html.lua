-- Small HTML form reader for the forum's normal HTTP forms; never runs scripts.
local M={}
local function utf8(n)
    if n<128 then return string.char(n) elseif n<2048 then return string.char(192+math.floor(n/64),128+n%64)
    elseif n<65536 then return string.char(224+math.floor(n/4096),128+math.floor(n/64)%64,128+n%64)
    elseif n<=1114111 then return string.char(240+math.floor(n/262144),128+math.floor(n/4096)%64,128+math.floor(n/64)%64,128+n%64) end
    return ''
end
function M.decode(s)
    return (s or ''):gsub('&([#%w]+);',function(e)
        local named={amp='&',lt='<',gt='>',quot='"',apos="'",nbsp=' '}
        if named[e] then return named[e] end
        local n=e:match('^#x(%x+)$');n=n and tonumber(n,16) or tonumber(e:match('^#(%d+)$'))
        return n and utf8(n) or '&'..e..';'
    end)
end
function M.escape(s)return tostring(s or ''):gsub('&','&amp;'):gsub('<','&lt;'):gsub('>','&gt;'):gsub('"','&quot;'):gsub("'",'&#39;')end
function M.attrs(tag)
    local out={}
    for key,quote,value in tag:gmatch('([%w_:%-]+)%s*=%s*([\'"])(.-)%2') do out[key:lower()]=M.decode(value) end
    for key,value in tag:gmatch('([%w_:%-]+)%s*=%s*([^%s>\'"]+)') do if out[key:lower()]==nil then out[key:lower()]=M.decode(value) end end
    return out
end
function M.form(html,field)
    -- Invision's noscript editor is an alternative to the rich editor, not an
    -- extra field. Posting both makes the server prefer the stale plain text.
    html=html:gsub('<[nN][oO][sS][cC][rR][iI][pP][tT][^>]*>.-</[nN][oO][sS][cC][rR][iI][pP][tT]%s*>','')
    for pos,tag in html:gmatch('()<[fF][oO][rR][mM]([^>]*)>') do
        local body=html:sub(pos+#tag+6):match('^(.-)</[fF][oO][rR][mM]%s*>') or ''
        local form={action=M.attrs(tag).action,fields={}}
        local valid=true
        for input in body:gmatch('<[iI][nN][pP][uU][tT]([^>]*)>') do
            local a=M.attrs(input);local kind=(a.type or ''):lower()
            if a.name and kind~='file' and kind~='submit' and kind~='button' and kind~='checkbox' and kind~='radio' then
                if form.fields[a.name]~=nil then valid=false end;form.fields[a.name]=a.value or ''
            end
        end
        for input,value in body:gmatch('<[tT][eE][xX][tT][aA][rR][eE][aA]([^>]*)>(.-)</[tT][eE][xX][tT][aA][rR][eE][aA]%s*>') do
            local a=M.attrs(input);if a.name then
                if form.fields[a.name]~=nil then valid=false end;form.fields[a.name]=M.decode(value)
            end
        end
        for input,value in body:gmatch('<[bB][uU][tT][tT][oO][nN]([^>]*)>(.-)</[bB][uU][tT][tT][oO][nN]%s*>') do
            local a=M.attrs(input);if a.name and (a.type or 'submit')=='submit' then form.fields[a.name]=a.value or '' end
        end
        if valid and form.action and form.fields[field]~=nil and form.fields.csrfKey and form.fields.csrfKey~='' then return form end
    end
end
function M.text(html)
    return M.decode((html or ''):gsub('<[bB][rR]%s*/?>','\n'):gsub('</[pP]%s*>','\n'):gsub('</[dD][iI][vV]%s*>','\n'):gsub('<[^>]*>',''))
end
function M.member(html)
    local header=html:match('^(.-)</[hH][eE][aA][dD][eE][rR]%s*>')
    if not header then return nil end
    return tonumber(header:match('href%s*=%s*[\'"][^\'"]-/profile/(%d+)[%-%/]'))
end
function M.articles(html)
    local out={}
    for tag,body in html:gmatch('<[aA][rR][tT][iI][cC][lL][eE]([^>]*)>(.-)</[aA][rR][tT][iI][cC][lL][eE]%s*>') do
        local a=M.attrs(tag);local id=tonumber((a.id or ''):match('[cC]omment[_%-]?(%d+)'))
        id=id or tonumber(body:match('#findComment%-(%d+)')) or tonumber(body:match('#comment%-(%d+)'))
        local member=tonumber(body:match('href%s*=%s*[\'"][^\'"]-/profile/(%d+)[%-%/]'))
        local stamp=body:match('<time[^>]-datetime=[\'"]([^\'"]+)')
        local posted
        if stamp then
            local y,m,d,h,n,s=stamp:match('^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)Z$')
            if y then
                local localTime=os.time({year=tonumber(y),month=tonumber(m),day=tonumber(d),hour=tonumber(h),min=tonumber(n),sec=tonumber(s),isdst=false})
                local offset=os.difftime(os.time(os.date('*t',localTime)),os.time(os.date('!*t',localTime)))
                posted=localTime+offset
            end
        end
        if id then out[#out+1]={id=id,member=member,html=body,text=M.text(body),posted=posted} end
    end
    return out
end
function M.contains(html,event)return html:find(event.startLink,1,true) and html:find(event.endLink,1,true) and true or false end
function M.append(html,event)
    if M.contains(html,event) then return html,false end
    local current,last,max=nil,nil,0
    for line in (M.text(html)..'\n'):gmatch('(.-)\n') do
        local day=line:match('==%s*(%d%d/%d%d/%d%d%d%d)%s*==')
        if day then current,last=day,day end
        local n=line:match('^%s*(%d+)%s*%-%s*%([A-Z0-9]+%)')
        if current==event.date and n then max=math.max(max,tonumber(n)) end
    end
    local e=M.escape;local start,finish=e(event.startLink),e(event.endLink)
    return html..'<p style="text-align:center;">'..(last==event.date and '' or '== '..e(event.date)..' ==<br>')..
        string.format('%d - (%s) - %s vs %s - (<a href="%s">%s</a> e <a href="%s">%s</a>) - (%s)</p>',
            max+1,e(event.kind),e(event.teamA),e(event.teamB),start,start,finish,finish,e(event.day)),true
end
function M.week(time)
    local d=os.date('*t',time);local back=(d.wday+5)%7
    local monday=os.time({year=d.year,month=d.month,day=d.day-back,hour=12})
    return os.date('%Y-%m-%d',monday),os.date('%d/%m/%Y',time)
end
function M.lastPage(html)
    for tag in html:gmatch('<[aA]([^>]*)>') do local a=M.attrs(tag);if a.rel=='last' and a.href then return a.href end end
    local body=html:match('<li[^>]-class=[\'"][^\'"]-ipsPagination_last[^\'"]*[\'"][^>]*>(.-)</li>')
    return body and M.attrs(body:match('<a([^>]*)>') or '').href
end
return M
