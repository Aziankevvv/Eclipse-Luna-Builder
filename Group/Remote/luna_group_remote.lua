-- Advanced Ender Pocket Computer: authorized controller and live group view.
local C=(function()
-- Eclipse Luna Orbital | CC:Tweaked 1.89.2, Minecraft 1.12.2
local C={proto="eclipse.luna.builder.group.v1"}
function C.hash(s)
 local h=0
 for i=1,#s do h=(h*131+s:byte(i))%2147483647 end
 return h
end
function C.read(path)
 local f=fs.open(path,"r"); if not f then return nil end
 local s=f.readAll(); f.close()
 local h,body=s:match("^(%d+)\n(.*)$")
 if not h or tonumber(h)~=C.hash(body) then return nil end
 local ok,v=pcall(textutils.unserialize,body)
 if ok and type(v)=="table" and type(v.seq)=="number" then return v end
end
function C.load(base)
 local a,b=C.read(base..".a"),C.read(base..".b")
 if a and b then return a.seq>=b.seq and a or b end
 if a or b then return a or b end
 if fs.exists(base..".a") or fs.exists(base..".b") then error("Both checkpoint copies invalid: "..base,0) end
 return nil
end
function C.save(base,v)
 v.seq=(v.seq or 0)+1
 local dst=base..(v.seq%2==1 and ".a" or ".b")
 local s=textutils.serialize(v)
 local tmp=base..".tmp"
 local f=assert(fs.open(tmp,"w"),"Cannot write checkpoint")
 f.write(tostring(C.hash(s)).."\n"..s); f.close()
 assert(C.read(tmp),"Checkpoint verification failed")
 if fs.exists(dst) then fs.delete(dst) end
 fs.move(tmp,dst)
end
function C.modem()
 for _,side in ipairs({"left","right","top","bottom","front","back"}) do
  if peripheral.getType(side)=="modem" then
   local p=peripheral.wrap(side)
   if p.isWireless and p.isWireless() then rednet.open(side);return side end
  end
 end
 error("Attach a wireless or Ender modem",0)
end
function C.integer(n)
 n=tonumber(n); if n and n==math.floor(n) then return n end
end
function C.pos(p)
 if not p then return "unknown" end
 return ("%d %d %d"):format(p.x,p.y,p.z)
end
return C
end)()
local REMOTE="eclipse.luna.builder.group.remote.v1"
local A={...};local cmd=A[1]or"run";local base="luna_group_remote_state"
local S=C.load(base)
if cmd=="help"then print("luna_group_remote setup HOST_ID PAIR_CODE");print("luna_group_remote | run | forget");return end
if cmd=="forget"then if fs.exists(base..".a")then fs.delete(base..".a")end;if fs.exists(base..".b")then fs.delete(base..".b")end;print("Pairing forgotten");return end
C.modem()
if cmd=="setup"then
 local host=C.integer(A[2]);local key=A[3]
 assert(host and host>=0 and type(key)=="string"and key:match("^%d%d%d%d%d%d%d%d$"),"Usage: luna_group_remote setup HOST_ID 8_DIGIT_CODE")
 local request=math.floor(os.clock()*1000)+os.getComputerID()
 rednet.send(host,{action="status",key=key,request=request},REMOTE)
 local deadline=os.clock()+6;local cfg
 while os.clock()<deadline do
  local id,m=rednet.receive(REMOTE,math.max(0,deadline-os.clock()))
  if id==host and type(m)=="table"and m.kind=="remote_reply"and m.request==request then cfg=m;break elseif not id then break end
 end
 assert(cfg,"Host did not acknowledge. Check host is running, pocket ID and code")
 S={seq=S and S.seq or 0,host=host,key=key,nonce=cfg.lastNonce or 0};C.save(base,S);C.save(base,S)
 print("Paired with host "..host);return
end
assert(cmd=="run" and S,"Pair first using luna_group_remote setup HOST_ID CODE")
local data,selected,pending,message,lastSeen,pendingSince=nil,0,nil,"Connecting...",-100,-100
local page=1
local request=0
local function send(action)
 request=request+1
 local m={action=action,key=S.key,request=request,chunkCap=1}
 if action~="status"then
  S.nonce=(S.nonce or 0)+1;C.save(base,S);C.save(base,S);m.nonce=S.nonce
  pending=m.nonce;pendingSince=os.clock();message="Sending "..action.."..."
 end
 rednet.send(S.host,m,REMOTE)
end
local function draw()
 local w,h=term.getSize()
 local function row(y,s,fg,bg)
  if y<1 or y>h then return end
  term.setCursorPos(1,y)
  if term.isColor()then term.setTextColor(fg or colors.white);term.setBackgroundColor(bg or colors.black)end
  term.write((s..string.rep(" ",w)):sub(1,w))
 end
 for y=1,h do row(y,"")end
 row(1," ECLIPSE LUNA | REMOTE",colors.white,colors.blue)
 local online=os.clock()-lastSeen<8
 row(2,"Host "..S.host.." "..(online and"CONNECTED"or"OFFLINE"),online and colors.lime or colors.red)
 if data then
  row(3,("%d/%d %.2f%%"):format(data.total,data.target,100*data.total/data.target),colors.lime)
  local phase=data.waitingRegion and(data.autoAlignPending and("AUTO ALIGN "..tostring(data.nchunks or 9).." CHUNKS")or("LOAD "..tostring(data.nchunks or 9).." CHUNKS / S"))or(data.depotRequested and"RETURN QUEUED"or(data.active and data.phase or"PAUSED "..data.phase))
  row(4,("Wave %d/%d | %d/%d"):format(data.job,data.jobs,page,math.ceil(#(data.workers or{})/8)),colors.cyan)
  local loading=data.loading
  if type(loading)=="table"and not data.waitingRegion then
   local prefix=loading.mode=="NEXT"and"BUILD NEXT"or loading.mode=="CLEANUP"and"CLEAN"or"LOAD"
   phase=("%s %d%% %d/%d"):format(prefix,loading.pct or 0,loading.ready or 0,loading.fleet or 0)
   if not data.active then phase="P "..phase elseif loading.mode=="DEPART"then phase=phase..(loading.check and" CHECK"or" GO")else phase=phase.." READY"end
  end
  row(5,phase,loading and loading.pct==100 and colors.lime or colors.yellow)
  if data.cx then row(6,("Chunks X%d-%d Z%d-%d"):format(data.cx,data.cx2 or data.cx+2,data.cz,data.cz2 or data.cz+2),colors.lightGray)end
  for n=1,8 do local i=(page-1)*8+n;local p=data.workers and data.workers[i];if p then
   local display=("%d %d %-10s %d"):format(n,p.id,p.status,p.done)
   row(n+6,display, p.status=="BLOCKED"and colors.red or p.status=="OFFLINE"and colors.orange or colors.cyan,selected==i and colors.gray or colors.black)
  end end
  local p=selected>0 and data.workers and data.workers[selected]
  if p then
   row(15,("ID %d | Fuel %s"):format(p.id,tostring(p.fuel or"-")),colors.yellow)
   row(16,"GPS "..C.pos(p.pos),colors.lightGray)
   local txt=tostring(p.detail or p.status);local y=17
   if p.loadMeter then txt=("Cargo %d/%d | "):format(p.loadMeter.have or 0,p.loadMeter.total or 0)..txt end
   while#txt>0 and y<=h-2 do row(y,txt:sub(1,w),colors.orange);txt=txt:sub(w+1);y=y+1 end
  else
   row(15,"Dock: "..tostring(data.dockID or"FREE"),colors.white)
   if loading and loading.material and loading.required then row(16,("Cargo %d/%d blocks"):format(loading.material,loading.required),colors.lightGray)
   else row(16,"1-8 details | 9 page",colors.lightGray)end
  end
 end
 local q=math.floor(w/3)
 local function button(label,n)return(label..string.rep(" ",n)):sub(1,n)end
 row(h-1,button("S START",q)..button("P PAUSE",q)..button("D DEPOT",w-2*q),colors.white,colors.blue)
 row(h,message or"R refresh  0 overview",online and colors.lightGray or colors.orange)
end
local function receive()
 while true do
  local id,m=rednet.receive(REMOTE)
  if id==S.host and type(m)=="table"and m.kind=="remote_reply"and m.status=="OK"then
   data=m;lastSeen=os.clock()
   if pending and(m.lastNonce or 0)>=pending then pending=nil;message=m.result or"Command acknowledged"
   elseif m.result then message=m.result
   elseif not pending and message~="Command not confirmed"then message="R refresh | 9 page"end
   draw()
  end
 end
end
local function controls()
 while true do
  local e,a,x,y=os.pullEvent()
  if e=="char"then
   a=a:lower()
   if a=="s"or a=="p"or a=="d"then if not pending and os.clock()-lastSeen<8 then send(a=="s"and"start"or a=="p"and"pause"or"depot")else message="Wait for host connection"end
   elseif a=="r"then send("status")
   elseif a=="0"then selected=0
   elseif a=="9"then page=page%math.max(1,math.ceil(data and #(data.workers or{})/8 or 1))+1;selected=0
   elseif tonumber(a)and tonumber(a)>=1 and tonumber(a)<=8 then selected=(page-1)*8+tonumber(a)end;draw()
  elseif e=="mouse_click"then
   local w,h=term.getSize()
   if y==h-1 and not pending and os.clock()-lastSeen<8 then local q=math.floor(w/3);send(x<=q and"start"or x<=2*q and"pause"or"depot")
   elseif y==h then page=page%math.max(1,math.ceil(data and #(data.workers or{})/8 or 1))+1;selected=0
   elseif y>=7 and y<=14 then selected=(page-1)*8+y-6 end;draw()
  end
 end
end
local function timer()
 while true do send("status");if pending and os.clock()-pendingSince>=8 then pending=nil;message="Command not confirmed"end;draw();sleep(2)end
end
parallel.waitForAny(receive,controls,timer)
