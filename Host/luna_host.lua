-- Control screen for the dedicated Eclipse Luna construction computer.
local C=(function()
-- Eclipse Luna Orbital | CC:Tweaked 1.89.2, Minecraft 1.12.2
local C={proto="eclipse.luna.builder.v1"}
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
local A={...};local cmd=A[1]or"help";local base="luna_host_state"
local S=C.load(base)
if cmd=="help" then
 print("luna_host setup TURTLE_ID")
 print("luna_host run | status")
 print("Live dashboard: S=Start/resume, P=Pause, R=Refresh")
 return
end
if cmd=="setup" then
 assert(not S,"Host already bound: keep its checkpoint")
 local id=C.integer(A[2]);assert(id and id>=0 and id~=os.getComputerID(),"Enter Turtle computer ID, not peripheral name")
 S={seq=0,worker=id};C.save(base,S);print("Host ID: "..os.getComputerID().." | Turtle: "..id);return
end
assert(S,"Run luna_host setup TURTLE_ID")
if cmd=="status" then print(textutils.serialize(S));return end
assert(cmd=="run","Unknown command")
C.modem()
local lastSeen=nil
local function request(action)
 rednet.send(S.worker,{kind="command",action=action},C.proto)
end
local mon=peripheral.find("monitor")
if mon then pcall(mon.setTextScale,1)end
local buttons={}
local function draw(t)
 local w,h=t.getSize()
 local function row(y,s,fg,bg)
  if y>h or y<1 then return end
  t.setCursorPos(1,y);if t.isColor()then t.setTextColor(fg or colors.white);t.setBackgroundColor(bg or colors.black)end
  t.write((s..string.rep(" ",w)):sub(1,w))
 end
 local p=S.report or {}
 local done,total=p.done or 0,p.total or 135248
 local pct=total>0 and done/total or 0
 local online=lastSeen and os.clock()-lastSeen<8
 row(1,"  ECLIPSE LUNA | CONSTRUCTION CONTROL",colors.white,colors.blue)
 row(2," Worker "..S.worker.." | "..(online and "CONNECTED" or "WAITING / OFFLINE"),online and colors.lime or colors.orange)
 row(3," Status: "..(p.status or "Awaiting worker"),p.status=="BLOCKED" and colors.red or colors.cyan)
 row(4,(" %d / %d blocks   %.2f%%"):format(done,total,100*pct),colors.white)
 local bw=math.max(w-4,1);local filled=math.floor(bw*pct)
 row(5," ["..string.rep("=",filled)..string.rep("-",bw-filled).."]",colors.lime)
 row(6," Origin: "..C.pos(p.origin),colors.lightGray)
 row(7," Start:  "..C.pos(p.start),colors.lightGray)
 row(8," Turtle: "..C.pos(p.pos),colors.white)
 row(9," Last:   "..C.pos(p.last),colors.white)
 row(10," "..tostring(p.last and p.last.material or ""),colors.cyan)
 row(11," Fuel: "..tostring(p.fuel or "-").." | Run "..tostring(p.r or "-"),colors.yellow)
 local detail=tostring(p.detail or "")
 local y=12
 while #detail>0 and y<h-2 do row(y,detail:sub(1,w),colors.orange);detail=detail:sub(w+1);y=y+1 end
 if h>=3 then
  row(h-1," [S] START / RESUME  [P] PAUSE  [R] REFRESH",colors.white,colors.blue)
  row(h," Progress saved locally | GPS on worker",colors.lightGray)
 end
 if t==mon then buttons={line=h-1}end
end
local function refresh() draw(term);if mon then pcall(draw,mon)end end
local function receive()
 while true do
  local id,m=rednet.receive(C.proto)
  if id==S.worker and type(m)=="table" and m.kind=="status" and type(m.done)=="number" and type(m.total)=="number" and type(m.seq)=="number" and m.done>=0 and m.done<=m.total then
   local p=S.report
   if not p or (p.id==m.id and p.origin.x==m.origin.x and p.origin.y==m.origin.y and p.origin.z==m.origin.z and m.seq>=p.seq and m.done>=p.done) then
    lastSeen=os.clock()
    -- Persist confirmed progress; movement reports without a new checkpoint
    -- are display-only until a new committed block or status arrives.
    if not p or m.seq>p.seq then S.report=m;C.save(base,S)
    else S.report=m end
    refresh()
   end
  end
 end
end
local function controls()
 while true do
  local e,a,x,y=os.pullEvent()
  if e=="char" then
   a=a:lower()
   if a=="s" then request("start")elseif a=="p"then request("pause")elseif a=="r"then request("status")end
  elseif e=="monitor_touch" and mon and y==buttons.line then
   if x<=19 then request("start")elseif x<=30 then request("pause")else request("status")end
  end
 end
end
local function timer()
 while true do refresh();request("status");sleep(2)end
end
parallel.waitForAny(receive,controls,timer)
