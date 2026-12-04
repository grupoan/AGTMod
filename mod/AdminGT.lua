script_name("AdminGT")
script_author("Dima_Fax")
script_version_number(62)
script_version("3.0.0")
script_dependencies("SAMPFUNCS", "SAMP.lua")
-- The release builder embeds the verified first core and its file manifest here.
local seed=__ADMINGT_SEED__
local store
local function retryOrStop(err)
 print('[AdminGT Loader] '..tostring(err))
 local rolled=store and store:failed()
 if rolled then
  print('[AdminGT Loader] Versao anterior selecionada. Recarregando...')
  wait(100);thisScript():reload();return
 end
 if type(sampAddChatMessage)=='function'and isSampAvailable()then
  sampAddChatMessage('{8c8c8c}AdminGT: {FF6B6B}Falha ao iniciar. A versao anterior foi preservada; veja moonloader.log.',-1)
 end
 wait(-1)
end
local ok,err=xpcall(function()
 local root=getWorkingDirectory()
 local Loader=assert(loadfile(root..'/lib/BulletTrack/update_installer.lua'))()
 assert(type(Loader)=='table'and Loader.protocol==1,'Inicializador Lua ausente ou incompativel')
 store=Loader.new(root)
 local active=store:select(seed)
 store:bind(active)
 AdminGTLoader={store=store,version=active,healthy=function()return store:healthy()end}
 assert(loadfile(store:folder(active)..'/core.lua'))()
 local run=assert(main,'Nucleo sem funcao main')
 main=function()
  local success,message=xpcall(run,debug.traceback)
  if not success then retryOrStop(message)end
 end
end,debug.traceback)
if not ok then main=function()retryOrStop(err)end end
