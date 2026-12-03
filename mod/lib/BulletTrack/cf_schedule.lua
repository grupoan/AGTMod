-- Calendar data only. The feed cannot issue game commands or contain Lua code.
local M={}
function M.day(now)return os.date('!%Y-%m-%d',now-10800)end
function M.timestamp(date,time)
 local y,m,d=date:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$');local h,n=time:match('^(%d%d):(%d%d)$')
 y,m,d,h,n=tonumber(y),tonumber(m),tonumber(d),tonumber(h),tonumber(n)
 if not y or y<2020 or y>2100 or not m or m<1 or m>12 or not d or d<1 or d>31 or not h or h>23 or not n or n>59 then return nil end
 local t=os.time({year=y,month=m,day=d,hour=h,min=n,sec=0,isdst=false});if not t then return nil end
 local offset=os.difftime(os.time(os.date('*t',t)),os.time(os.date('!*t',t)))
 local utc=t+offset+10800
 if os.date('!%Y-%m-%d %H:%M',utc-10800)~=date..' '..time then return nil end
 return utc
end
local function text(v,max)
 return type(v)=='string'and #v>0 and #v<=max and not v:find('[%c{}<>|]')
end
function M.validate(data)
 if type(data)~='table'or data.schema~=1 or data.timezone~='America/Sao_Paulo'or type(data.events)~='table'or #data.events>300 then return nil,'Formato de agenda invalido'end
 local start=type(data.week_start)=='string'and M.timestamp(data.week_start,'00:00')
 local ending=type(data.week_end)=='string'and M.timestamp(data.week_end,'23:59')
 if not start or not ending or ending<start or ending-start>7*86400 then return nil,'Periodo de agenda invalido'end
 local ids,events={},{}
 for _,e in ipairs(data.events)do
  if type(e)~='table'or not text(e.id,90)or not e.id:match('^[%w_%-]+$')or ids[e.id]or not text(e.team_a,48)or not text(e.team_b,48)or not text(e.competition,140)
   or not({CF=true,X5=true,CAMP=true})[e.kind]or type(e.date)~='string'or type(e.time)~='string'then return nil,'Confronto invalido'end
  local at=M.timestamp(e.date,e.time)
  if not at or at<start or at>ending then return nil,'Confronto fora da semana'end
  ids[e.id]=true;events[#events+1]={id=e.id,teamA=e.team_a,teamB=e.team_b,kind=e.kind,competition=e.competition,date=e.date,time=e.time,at=at}
 end
 table.sort(events,function(a,b)return a.at==b.at and a.id<b.id or a.at<b.at end)
 return {events=events,weekStart=data.week_start,weekEnd=data.week_end,source=data.source,ends=ending+60}
end
function M.current(data,now,done,active)
 local current,nextEvent,simultaneous=nil,nil,0
 if not data or now>=data.ends then return nil,nil,0 end
 for _,e in ipairs(data.events)do if e.kind=='CF'and not(done and done[e.id])then
  if e.at<=now and now-e.at<2700 and(not current or e.at>current.at)then current=e end
  if e.at>now and not nextEvent then nextEvent=e end
 end end
 if active and active.agendaId then for _,e in ipairs(data.events)do if e.id==active.agendaId and e.kind=='CF'then current=e;break end end end
 if current then for _,e in ipairs(data.events)do if e.id~=current.id and e.kind=='CF'and e.at==current.at and not(done and done[e.id])then simultaneous=simultaneous+1 end end end
 return current,nextEvent,simultaneous
end
return M
