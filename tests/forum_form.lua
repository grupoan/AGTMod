package.path='mod/?.lua;'..package.path
local Html=require 'lib.BulletTrack.forum_html'
local function page(field)
 return '<form action="/forum/topic/1-test/?do=editComment"><input name="csrfKey" value="test-token">'..
  '<noscript><textarea name="'..field..'_noscript">Conteudo antigo</textarea></noscript>'..
  '<textarea name="'..field..'">&lt;p&gt;Conteudo preservado&lt;/p&gt;</textarea></form>'
end
for _,field in ipairs({'comment_value','topic_comment_1'})do
 local form=assert(Html.form(page(field),field))
 assert(form.fields[field]=='<p>Conteudo preservado</p>')
 assert(form.fields[field..'_noscript']==nil,'Alternative editor must not override submitted content')
 assert(form.fields.csrfKey=='test-token')
end
assert(not Html.form('<form action="/forum/"><input name="csrfKey" value=""><textarea name="comment_value">test</textarea></form>','comment_value'))
local event={kind='CF',teamA='JGT',teamB='FJY',startLink='https://example.test/start.png',endLink='https://example.test/end.png',date='03/12/2026',day='03/12'}
local existing='<p style="text-align:center;">Reports anteriores</p>'
local updated,changed=Html.append(existing,event)
assert(changed and updated:sub(1,#existing)==existing,'Existing formatting must be preserved')
assert(updated:sub(#existing+1):find('<p style="text-align:center;">== 03/12/2026 ==',1,true),'New day and event must be centered')
local unchanged,duplicated=Html.append(updated,event)
assert(unchanged==updated and not duplicated,'Retry must not duplicate an existing entry')
return 'Forum form regression checks passed'
