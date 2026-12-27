-- 3x3 chunk convoy host. All eight workers share a single dock and a
-- durable barrier at every movement segment and construction phase.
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
local U=(function()
-- Byte-checked update from this project's fixed public release URL.
local U={url="https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/luna_group_worker.lua"}
function U.hash(data)
 local h=0
 for i=1,#data do h=(h*131+data:byte(i))%2147483647;if i%16384==0 then sleep(0)end end
 return h
end
function U.download(url,C)
 assert(url==U.url,"Unsupported update source")
 assert(http and http.get,"HTTP unavailable")
 local h,e=http.get(url,nil,true);assert(h,"Download failed: "..tostring(e))
 local data=h.readAll();h.close()
 assert(type(data)=="string"and #data>100000 and #data<900000 and data:find("3x3 group worker",1,true),"Invalid group worker download")
 assert(load(data,"@luna_group_update"),"New worker has invalid Lua")
 return data,U.hash(data)
end
function U.read(path)
 local f=assert(fs.open(path,"r"),"Cannot read "..path);local s=f.readAll();f.close();return s
end
function U.write(path,data)
 local f=assert(fs.open(path,"w"),"Cannot write "..path);f.write(data);f.close()
 assert(U.read(path)==data,"Write verification failed for "..path)
end
function U.install(C,data,hash,path)
 if not fs.exists(path)and fs.exists(path..".lua")then path=path..".lua"end
 local name=fs.getName(path)
 assert(name=="luna_fleet_worker.lua"or name=="luna_group_worker.lua","Unexpected worker filename")
 assert(U.hash(data)==hash,"Download checksum mismatch")
 if U.read(path)==data then return false end
 local tmp,backup=path..".update",path..".previous"
 assert(not fs.exists(backup),"Prior update backup exists; inspect before retry")
 if fs.exists(tmp)then fs.delete(tmp)end
 U.write(tmp,data);assert(U.hash(U.read(tmp))==hash,"Staged checksum mismatch")
 -- The known default startup can restore a verified staged worker or backup
 -- if power is interrupted between the two rename operations.
 local boot="startup.lua"
 if fs.exists(boot)then
  local original=U.read(boot)
  local basic='sleep(5)\nwhile true do\n shell.run("'..name:gsub("%.lua$","")..'","auto")\n sleep(10)\nend\n'
  if original==basic then
   local recovery='local p='..string.format("%q",path)..'\nlocal old=p..".previous"\nlocal stage=p..".update"\nif not fs.exists(p) then\n if fs.exists(old) then fs.move(old,p) end\nend\nif fs.exists(p) and fs.exists(old) then fs.delete(old) end\nif fs.exists(p) and fs.exists(stage) then fs.delete(stage) end\n'
   assert(not fs.exists(boot..".previous"),"Startup backup already exists")
   U.write(boot..".update",recovery..basic)
   fs.move(boot,boot..".previous")
   local ok,err=pcall(fs.move,boot..".update",boot)
   if not ok then if not fs.exists(boot)then fs.move(boot..".previous",boot)end;error(err,0)end
   fs.delete(boot..".previous")
  end
 end
 fs.move(path,backup)
 local ok,err=pcall(fs.move,tmp,path)
 if not ok then
  if not fs.exists(path)and fs.exists(backup)then fs.move(backup,path)end
  error(err,0)
 end
 if U.read(path)~=data then
  fs.delete(path);fs.move(backup,path);error("New file verification failed; original restored",0)
 end
 fs.delete(backup)
 return true
end
return U

end)()
local M=(function()
-- Only explicitly registered sources; exact vanilla item ID and damage.
local M={}
function M.key(i)
 if type(i)~="table" or type(i.name)~="string" or (i.nbtHash and i.nbtHash~="") then return nil end
 return i.name.."@"..tostring(i.damage or i.metadata or 0)
end
function M.methods(n)
 local ok,ms=pcall(peripheral.getMethods,n);local out={}
 if ok and ms then for _,m in ipairs(ms)do out[m]=true end end
 return out
end
function M.condenser(n)return type(n)=="string"and n:lower():match("^projecte:condenser[%w_]*_%d+$")~=nil end
function M.inventory(n,source)
 local m=M.methods(n)
 if not(m.list and m.size and (not source or m.pushItems))then return false end
 local ok,v=pcall(peripheral.call,n,"list")
 return ok and type(v)=="table"
end
function M.list(n)
 local ok,v=pcall(peripheral.call,n,"list")
 assert(ok and type(v)=="table","Cannot list "..n)
 return v
end
function M.sourceRule(n,target)
 assert(M.inventory(n,true),"Source unavailable: "..n)
 local size=peripheral.call(n,"size")
 if M.condenser(n)then
  assert(size==84 or size==91,"Unsupported condenser layout: "..n.." size "..tostring(size))
  if size==91 then assert(target and target:match("^minecraft:[%w_]+@%d+$"),"MK1 requires explicit ITEM@META target")end
  return {size=size,target=target,condenser=true}
 end
 return {size=size,condenser=false}
end
function M.candidate(n)
 local s=n:lower()
 return M.condenser(n)or s:find("chest",1,true)or s:find("binniecore:tile_machine",1,true)
  or s:find("black_hole",1,true)or s:find("blackhole",1,true)
end
function M.makeManifest(need,palette)
 assert(type(need)=="table","Missing request manifest")
 local slots,amount,total={}, {},0
 for k,n in pairs(need)do assert(type(k)=="number" and palette[k] and type(n)=="number"and n==math.floor(n)and n>=1 and n<=960,"Invalid material request")end
 for k,p in ipairs(palette)do
  local n=need[k]or 0
  if n>0 then
   local key=p.name.."@"..p.meta
   amount[k]=n;total=total+n
   while n>0 do local q=math.min(64,n);slots[#slots+1]={k=k,key=key,count=q};n=n-q end
  end
 end
 assert(#slots>0 and #slots-(need[17] and 1 or 0)<=15 and total<=1024 and (need[17] or 0)<=64,"Request exceeds 15 material stacks + fuel")
 return slots,amount
end
function M.validateDock(list,slots,ready)
 local counts={}
 for idx,it in pairs(list)do
  if idx<=16 then
  local want=slots[idx]
  assert(want and M.key(it)==want.key and type(it.count)=="number"and it.count>0 and it.count<=want.count,"Unexpected pickup contents in slot "..tostring(idx))
  counts[want.k]=(counts[want.k]or 0)+it.count
  end
 end
 return counts
end
function M.same(a,b)
 for k,v in pairs(a)do if b[k]~=v then return false end end
 for k,v in pairs(b)do if a[k]~=v then return false end end
 return true
end
-- source list is indexed once per attempt; returns have priority; only MK2
-- output slots are exposed and MK1 is restricted to its manually registered target.
function M.sourceIndex(cfg)
 local idx={}
 local names={cfg.pickup}
 local other={}
 for n in pairs(cfg.sources or {})do other[#other+1]=n end
 table.sort(other);for _,n in ipairs(other)do names[#names+1]=n end
 for _,n in ipairs(names)do
  local rule=n==cfg.pickup and {size=peripheral.call(n,"size")}or cfg.sources[n]
  local ok,items=pcall(M.list,n)
  if ok and rule then
   if rule.condenser then
    local okSize,s=pcall(peripheral.call,n,"size");if not okSize or s~=rule.size then items={}end
   end
   local arr={}
   for slot,it in pairs(items)do
    local key=M.key(it)
    if type(slot)=="number"and (n~=cfg.pickup or slot>16) and key and type(it.count)=="number"and it.count>0
     and (not rule.condenser or (rule.size==84 and slot>=43 and slot<=84)or(rule.size==91 and key==rule.target and slot>=1 and slot<=91))then
     arr[#arr+1]={name=n,slot=slot,key=key,count=it.count}
    end
   end
   table.sort(arr,function(a,b)return a.slot<b.slot end)
   for _,v in ipairs(arr)do idx[v.key]=idx[v.key]or{};idx[v.key][#idx[v.key]+1]=v end
  end
 end
 return idx
end
-- Idempotent fill: physical pickup slots are the source of truth. Never remove
-- contents, never insert anything into a condenser, never fill a READY batch.
function M.fill(cfg,slots)
 local dock=M.list(cfg.pickup);M.validateDock(dock,slots)
 local idx=M.sourceIndex(cfg);local missing={}
 for i,w in ipairs(slots)do
  local have=dock[i]and dock[i].count or 0
  local still=w.count-have
  for _,s in ipairs(idx[w.key]or{})do
   if still<=0 then break end
   if s.count>0 then
    local req=math.min(still,s.count)
    local got=peripheral.call(s.name,"pushItems",cfg.pickup,s.slot,req,i)
    assert(type(got)=="number"and got>=0 and got<=req,"Uncertain transfer from "..s.name)
    local now=M.list(cfg.pickup);M.validateDock(now,slots)
    local actual=now[i]and now[i].count or 0
    assert(actual==have+got,"Pickup transfer verification failed")
    if s.name==cfg.pickup then
     local left=now[s.slot]and now[s.slot].count or 0
     assert(left==s.count-got,"Dock stock transfer verification failed")
    end
    dock=now;have=actual;still=w.count-have;s.count=s.count-got
   end
  end
  if still>0 then missing[w.k]=(missing[w.k]or 0)+still end
 end
 local counts=M.validateDock(M.list(cfg.pickup),slots)
 return missing,counts
end
-- Preserve all returned materials and fuel in the same chest. Move only
-- occupied staging slots to the storage section, never overwrite a stack.
function M.clearStage(cfg)
 local name=cfg.pickup
 local size=peripheral.call(name,"size")
 for i=1,16 do
  local list=M.list(name)
  while list[i] do
   local src=list[i];local key=M.key(src)
   assert(key,"Unsupported item in docking slot "..i)
   local dst
   for j=17,size do local it=list[j];if it and M.key(it)==key and it.count<64 then dst=j;break end end
   if not dst then for j=17,size do if not list[j] then dst=j;break end end end
   assert(dst,"Dock storage full: free slots 17 onwards")
   local previous=list[dst]and list[dst].count or 0
   local count=math.min(src.count,64-previous)
   local got=peripheral.call(name,"pushItems",name,i,count,dst)
   assert(type(got)=="number"and got>0 and got<=count,"Dock cannot move items between its own slots")
   local now=M.list(name);local left=now[i]and now[i].count or 0
   assert(left==src.count-got and (not now[i]or M.key(now[i])==key) and now[dst] and M.key(now[dst])==key and now[dst].count==previous+got,"Dock internal transfer verification failed")
   list=now
  end
 end
end
return M

end)()
local F=(function()
local F={}
local bounds={
 [1]={0,226},
 [2]={0,113,226},
 [3]={0,97,130,226},
 [4]={0,86,113,141,226},
 [5]={0,70,104,123,157,226},
 [6]={0,55,97,113,130,172,226},
 [7]={0,48,91,107,120,136,179,226},
 [8]={0,44,86,101,113,126,141,183,226},
}

function F.range(n,i)
 assert(bounds[n] and i>=1 and i<=n and i==math.floor(i),"Invalid sector")
 return bounds[n][i],bounds[n][i+1]-1
end
function F.park(o,n,i,anchor)
 local a,b=F.range(n,i)
 if anchor then return {x=anchor.x+2*((i-1)%2),y=anchor.y,z=anchor.z+2*math.floor((i-1)/2)}end
 return {x=o.x+math.floor((a+b)/2),y=o.y+64,z=o.z-2}
end
-- Extract disjoint x sectors, excluding the exact already committed global
-- prefix. Preserve the original bottom-up serpentine route and item metadata.
function F.partition(B,n,index,prefix)
 local a,b=F.range(n,index)
 assert(type(prefix)=="number" and prefix>=0 and prefix<=B.total and prefix==math.floor(prefix),"Invalid completed prefix")
 local out,counts,total,global,hash={}, {},0,0,0
 for i=1,#B.runs,10 do
  local s=B.runs:sub(i,i+9)
  local y,z,x,num,k=tonumber(s:sub(1,2),16),tonumber(s:sub(3,4),16),tonumber(s:sub(5,6),16),tonumber(s:sub(7,8),16),tonumber(s:sub(9,10),16)
  local row=y%2==0 and z or B.l-1-z;local d=row%2==0 and 1 or -1
  local low=math.max(0,prefix-global,d==1 and a-x or x-b)
  local high=math.min(num-1,d==1 and b-x or x-a)
  if low<=high then
   local count=high-low+1
   local v={y,z,x+d*low,count,k}
   out[#out+1]=("%02x%02x%02x%02x%02x"):format(v[1],v[2],v[3],v[4],v[5])
   for _,byte in ipairs(v)do hash=(hash*131+byte)%2147483647 end
   counts[k]=(counts[k]or 0)+count;total=total+count
  end
  global=global+num
  if i%20480==1 then sleep(0)end
 end
 assert(global==B.total,"Invalid global blueprint")
 B.runs=table.concat(out);B.checksum=hash;B.total=total
 for k,p in ipairs(B.palette)do p.count=counts[k]or 0 end
 return B
end
return F

end)()
local G=(function()
local G={prefix=526,modX=6,modZ=8,jobs={
 {rx=1,rz=0,wave=1,counts={0,0,11,151,235,308,388,620}},
 {rx=1,rz=0,wave=2,counts={0,0,0,0,0,0,0,549}},
 {rx=2,rz=0,wave=1,counts={776,740,792,704,745,752,791,715}},
 {rx=2,rz=0,wave=2,counts={467,520,605,655,550,624,499,517}},
 {rx=2,rz=0,wave=3,counts={0,0,32,38,70,0,0,0}},
 {rx=3,rz=0,wave=1,counts={694,356,285,216,96,0,0,0}},
 {rx=3,rz=0,wave=2,counts={193,0,0,0,0,0,0,0}},
 {rx=4,rz=1,wave=1,counts={652,589,247,119,14,0,0,0}},
 {rx=4,rz=1,wave=2,counts={219,0,0,0,0,0,0,0}},
 {rx=3,rz=1,wave=1,counts={74,159,238,328,488,648,655,677}},
 {rx=3,rz=1,wave=2,counts={0,0,0,0,0,0,62,229}},
 {rx=2,rz=1,wave=1,counts={548,616,700,734,807,620,565,571}},
 {rx=2,rz=1,wave=2,counts={345,583,566,647,558,507,559,146}},
 {rx=2,rz=1,wave=3,counts={0,0,239,399,543,124,0,0}},
 {rx=2,rz=1,wave=4,counts={0,0,0,94,39,0,0,0}},
 {rx=1,rz=1,wave=1,counts={732,650,611,418,295,213,114,206}},
 {rx=1,rz=1,wave=2,counts={98,51,0,0,0,0,0,0}},
 {rx=0,rz=1,wave=1,counts={0,0,0,34,163,361,650,632}},
 {rx=0,rz=1,wave=2,counts={0,0,0,0,0,0,9,313}},
 {rx=0,rz=2,wave=1,counts={0,751,798,844,833,696,769,769}},
 {rx=0,rz=2,wave=2,counts={0,589,580,568,648,736,586,633}},
 {rx=0,rz=2,wave=3,counts={0,0,356,288,170,81,164,254}},
 {rx=1,rz=2,wave=1,counts={882,754,675,432,432,470,741,799}},
 {rx=1,rz=2,wave=2,counts={654,585,247,0,0,0,611,591}},
 {rx=1,rz=2,wave=3,counts={251,361,0,0,0,0,729,621}},
 {rx=1,rz=2,wave=4,counts={0,0,0,0,0,0,407,565}},
 {rx=2,rz=2,wave=1,counts={839,872,761,715,829,762,867,823}},
 {rx=2,rz=2,wave=2,counts={530,695,844,773,735,719,691,413}},
 {rx=2,rz=2,wave=3,counts={479,572,376,501,375,568,594,572}},
 {rx=2,rz=2,wave=4,counts={461,193,0,0,0,0,250,533}},
 {rx=3,rz=2,wave=1,counts={793,624,432,432,432,681,798,844}},
 {rx=3,rz=2,wave=2,counts={582,553,0,0,0,656,580,568}},
 {rx=3,rz=2,wave=3,counts={566,634,0,0,0,15,356,288}},
 {rx=3,rz=2,wave=4,counts={661,3,0,0,0,0,0,0}},
 {rx=3,rz=2,wave=5,counts={12,0,0,0,0,0,0,0}},
 {rx=4,rz=2,wave=1,counts={833,695,771,769,882,760,666,0}},
 {rx=4,rz=2,wave=2,counts={581,731,584,695,654,590,136,0}},
 {rx=4,rz=2,wave=3,counts={237,87,164,192,251,314,0,0}},
 {rx=4,rz=3,wave=1,counts={636,585,318,241,79,0,0,0}},
 {rx=4,rz=3,wave=2,counts={330,73,0,0,0,0,0,0}},
 {rx=3,rz=3,wave=1,counts={70,63,190,280,408,638,657,668}},
 {rx=3,rz=3,wave=2,counts={0,0,0,0,0,0,60,354}},
 {rx=2,rz=3,wave=1,counts={535,583,704,791,762,623,540,576}},
 {rx=2,rz=3,wave=2,counts={402,562,640,593,515,494,570,214}},
 {rx=2,rz=3,wave=3,counts={0,76,198,522,502,164,37,0}},
 {rx=2,rz=3,wave=4,counts={0,0,0,1,203,0,0,0}},
 {rx=1,rz=3,wave=1,counts={671,641,560,363,247,159,20,259}},
 {rx=1,rz=3,wave=2,counts={224,60,0,0,0,0,0,0}},
 {rx=0,rz=3,wave=1,counts={0,0,0,150,258,430,710,647}},
 {rx=0,rz=3,wave=2,counts={0,0,0,0,0,0,20,420}},
 {rx=1,rz=4,wave=1,counts={0,0,62,206,283,362,482,637}},
 {rx=1,rz=4,wave=2,counts={0,0,0,0,0,0,0,603}},
 {rx=2,rz=4,wave=1,counts={801,760,821,737,789,790,783,766}},
 {rx=2,rz=4,wave=2,counts={464,553,539,589,542,644,558,486}},
 {rx=2,rz=4,wave=3,counts={49,14,121,125,86,0,18,78}},
 {rx=3,rz=4,wave=1,counts={657,452,333,264,176,10,0,0}},
 {rx=3,rz=4,wave=2,counts={270,0,0,0,0,0,0,0}},
}}

function G.region(origin,job)
 local j=assert(G.jobs[job]);return {x=origin.x-origin.x%16+j.rx*48,z=origin.z-origin.z%16+j.rz*48}
end
function G.formation(origin,job,i)
 local r=G.region(origin,job)
 return {x=r.x+18+2*((i-1)%2),z=r.z+18+2*math.floor((i-1)/2)}
end
function G.strip(origin,job,i)
 local r=G.region(origin,job);return r.x+(i-1)*6,r.x+i*6-1,r.z,r.z+47
end
function G.steps(origin,parks,job)
 local a=parks[1];local b=G.formation(origin,job,1)
 local path={{dx=0,dz=0}};local dx,dz=0,0
 local function sign(v)return v<0 and -1 or 1 end
 while dx~=b.x-a.x do dx=dx+sign(b.x-a.x-dx)*math.min(8,math.abs(b.x-a.x-dx));path[#path+1]={dx=dx,dz=dz}end
 while dz~=b.z-a.z do dz=dz+sign(b.z-a.z-dz)*math.min(8,math.abs(b.z-a.z-dz));path[#path+1]={dx=dx,dz=dz}end
 local s={{kind="LOAD"},{kind="UP"}}
 for n=2,#path do s[#s+1]={kind="MOVE",dx=path[n].dx,dz=path[n].dz}end
 s[#s+1]={kind="ALIGN"};s[#s+1]={kind="DOWN"};s[#s+1]={kind="BUILD"};s[#s+1]={kind="UPBACK"};s[#s+1]={kind="ALIGNBACK"}
 for n=#path-1,1,-1 do s[#s+1]={kind="MOVE",dx=path[n].dx,dz=path[n].dz}end
 s[#s+1]={kind="PARK"};return s
end
return G

end)()
local palette=(function()
return {
{name="minecraft:concrete",meta=15,label="Black Concrete",count=833},
{name="minecraft:concrete",meta=7,label="Gray Concrete",count=23889},
{name="minecraft:quartz_block",meta=1,label="Chiseled Quartz Block",count=470},
{name="minecraft:stained_glass",meta=9,label="Cyan Stained Glass",count=12052},
{name="minecraft:stained_glass",meta=11,label="Blue Stained Glass",count=14936},
{name="minecraft:glass",meta=0,label="Glass",count=2800},
{name="minecraft:gold_block",meta=0,label="Block of Gold",count=788},
{name="minecraft:sea_lantern",meta=0,label="Sea Lantern",count=6360},
{name="minecraft:concrete",meta=11,label="Blue Concrete",count=15312},
{name="minecraft:quartz_block",meta=2,label="Pillar Quartz Block",count=7697},
{name="minecraft:quartz_block",meta=0,label="Block of Quartz",count=38345},
{name="minecraft:concrete",meta=8,label="Light Gray Concrete",count=4607},
{name="minecraft:stained_glass",meta=3,label="Light Blue Stained Glass",count=1520},
{name="minecraft:stained_glass",meta=15,label="Black Stained Glass",count=1156},
{name="minecraft:concrete",meta=9,label="Cyan Concrete",count=691},
{name="minecraft:stained_glass",meta=10,label="Purple Stained Glass",count=3792},
}

end)()
palette[17]={name="minecraft:coal_block",meta=0,label="Block of Coal"}
local A={...};local cmd=A[1]or"help";local base="luna_group_host_state"
local REMOTE="eclipse.luna.builder.group.remote.v1"
local S=C.load(base)
local function help()
 print("luna_group_host setup GATHERED")
 print("luna_group_host positions | status | run")
 print("luna_group_host remote POCKET_ID | remote off")
 print("luna_group_host parkheight Y | updateworkers")
 print("S=start/resume, P=pause, 1-8=details, 0=automatic")
end
if cmd=="help"then help();return end
if cmd=="setup"then
 assert(not S,"Group already configured; preserve checkpoints")
 assert(A[2]=="GATHERED","Pause and stop old fleet; gather all eight at parks before confirming")
 local old=assert(C.load("luna_fleet_host_state"),"Existing fleet configuration required")
 assert(old.count==8 and old.prefix==G.prefix and old.parkBase,"Requires configured eight-worker compact Fleet")
 assert(old.origin.x%16==G.modX and old.origin.z%16==G.modZ and old.origin.y+74<=255,"Origin incompatible with generated group blueprint")
 assert(M.inventory(old.pickup,true),"Shared dock unavailable")
 local parks={};for i=1,8 do parks[i]=F.park(old.origin,8,i,old.parkBase)end
 S={seq=0,ids=old.ids,origin=old.origin,dock=old.dock,parks=parks,prefix=old.prefix,pickup=old.pickup,sources=old.sources,
 ready={},acks={},lastReleased={},reports={},progress={},job=1,step=1,serial=1,active=false,complete=false}
 C.save(base,S);C.save(base,S)
 print("3x3 group configured; old fleet state preserved. Use positions.");return
end
assert(S,"Run group setup GATHERED first")
if cmd=="parkheight"then
 assert(not S.active,"Pause the group first")
 local y=C.integer(A[2]);assert(y and y>=S.dock.y+2 and y<=S.origin.y+64,"Park Y must be above dock and below flight plane")
 assert(not S.relocating,"Park relocation already in progress")
 if y==S.parks[1].y then print("Parks are already at Y"..y);return end
 S.parkHeightRequest=y;C.save(base,S);C.save(base,S)
 print("Park relocation to Y"..y.." queued for next safe group park barrier")
 return
end
if cmd=="updateworkers"then
 assert(not S.active,"Pause the group before updating")
 C.modem()
 local data,hash=U.download(U.url,C);local size=#data;data=nil
 local nonce=tostring(os.getComputerID())..":"..tostring(os.epoch and os.epoch("utc")or os.clock())
 local pending={};for _,id in ipairs(S.ids)do pending[id]=true end
 local deadline=os.clock()+120;local last=-100
 while next(pending)and os.clock()<deadline do
  if os.clock()-last>=7 then for id in pairs(pending)do rednet.send(id,{kind="command",action="update",nonce=nonce,url=U.url,hash=hash,size=size},C.proto)end;last=os.clock()end
  local id,m=rednet.receive(C.proto,1)
  if pending[id]and type(m)=="table"and m.kind=="update_reply"and m.nonce==nonce then
   if m.status~="WORKING"then print(id..": "..tostring(m.status).." "..tostring(m.detail or""));pending[id]=nil end
  end
 end
 for id in pairs(pending)do print(id..": OFFLINE / no acknowledgement")end
 print("Update finished; keep group paused until workers report ready")
 return
end
local function indexOf(id)for i,n in ipairs(S.ids)do if id==n then return i end end end
local function positions()for i,id in ipairs(S.ids)do print(id.." => "..C.pos(S.parks[i]))end;print("Dock: "..C.pos(S.dock))end
if cmd=="positions"then positions();return end
if cmd=="status"then
 local report={};for k,v in pairs(S)do report[k]=v end
 if S.remote then report.remote={id=S.remote.id,lastNonce=S.remote.lastNonce}end
 print(textutils.serialize(report));return
end
if cmd=="remote"then
 if A[2]=="off"then S.remote=nil;C.save(base,S);C.save(base,S);print("Remote access disabled");return end
 local id=C.integer(A[2]);assert(id and id>=0 and id~=os.getComputerID()and not indexOf(id),"Enter Advanced Ender Pocket Computer ID")
 local seed=(os.epoch and os.epoch("utc")or math.floor(os.clock()*1000)+os.getComputerID())%2147483647
 math.randomseed(seed);local key=string.format("%08d",math.random(0,99999999))
 S.remote={id=id,key=key,lastNonce=0};C.save(base,S);C.save(base,S)
 print("Pocket ID: "..id);print("Pairing code: "..key);print("Keep this code private; enter it on your pocket.");return
end
assert(cmd=="run","Unknown command")
C.modem()
local function persist()C.save(base,S);C.save(base,S)end
local function reply(id,m)rednet.send(id,m,C.proto)end
local function allReady()
 for _,id in ipairs(S.ids)do if S.ready[id]==nil then return false end end;return true
end
local function baseline()
 local n=S.prefix;for _,v in pairs(S.ready)do n=n+v end;return n
end
local function oldVector()
 if not allReady()then return nil end
 local v={};for i,id in ipairs(S.ids)do v[i]=S.ready[id]end;return v
end
local stepsCache,stepsJob
local function step()
 if S.relocating then return {kind="RELOCATE",parkY=S.relocating.y}end
 if S.job>#G.jobs then return {kind="CLEANUP"}end
 if stepsJob~=S.job then stepsCache=G.steps(S.origin,S.parks,S.job);stepsJob=S.job end
 return stepsCache[S.step]
end
local function advance()
 for _,id in ipairs(S.ids)do if not S.acks[id]then return end end
 assert(not S.lease,"Cannot advance while a dock lease is held")
 if S.relocating then
  for _,p in ipairs(S.parks)do p.y=S.relocating.y end
  S.relocating=nil;S.parkHeightRequest=nil;S.serial=S.serial+1
 else
  local finished=step().kind
  if S.job>#G.jobs then S.complete=true;S.active=false
  else
   if S.step>=#stepsCache then S.job=S.job+1;S.step=1 else S.step=S.step+1 end
   S.serial=S.serial+1
  end
  if not S.complete and S.parkHeightRequest and (finished=="LOAD"or finished=="PARK")then
   S.relocating={y=S.parkHeightRequest}
  end
 end
 S.acks={}
 if not S.complete and not S.relocating and S.job<=#G.jobs and G.jobs[S.job].wave==1 and step().kind=="ALIGN"then
  S.active=false;S.waitingRegion=true
 end
 persist()
end
local lastSeen,queue,queued={},{},{}
local function removeQueue(id)
 queued[id]=nil
 for i=#queue,1,-1 do if queue[i]==id then table.remove(queue,i)end end
end
local function samePos(a,b)return a and b and a.x==b.x and a.y==b.y and a.z==b.z end
local maxima={17160,16976,16926,16297,17479,16502,16844,16538}
local function onMessage(id,m)
 local idx=indexOf(id);if not idx or type(m)~="table"then return end
 if m.kind=="config"then
  reply(id,{kind="config_reply",index=idx,origin=S.origin,dock=S.dock,park=S.parks[idx],prefix=S.prefix});return
 elseif m.kind=="ready"then
  local n=C.integer(m.oldDone);local expected=S.parks[idx]
  local parkOK=samePos(m.park,expected)or(S.relocating and m.park and m.park.x==expected.x and m.park.z==expected.z and m.park.y==S.relocating.y)
  assert(n and n>=0 and n<=maxima[idx]and parkOK,"Invalid migration checkpoint")
  if S.ready[id]==nil then assert(not S.active,"Migration is already running");S.ready[id]=n;persist()
  else assert(S.ready[id]==n,"Original progress changed")end
  lastSeen[id]=os.clock();reply(id,{kind="ready_reply",status="OK"});return
 elseif m.kind=="status"then
  if S.ready[id]~=nil and type(m.done)=="number"and m.done>=0 and m.done<=135248 and type(m.seq)=="number"then
   local prior=S.reports[id]
   if not prior or m.seq>=prior.seq and m.done>=prior.done then
    S.reports[id]=m;lastSeen[id]=os.clock()
    if not prior or prior.status~=m.status or m.done-prior.done>=128 then C.save(base,S)end
   end
  end
  return
 elseif m.kind=="poll"then
  if S.complete then reply(id,{kind="poll_reply",status="COMPLETE"});return end
  if not S.active or not allReady()then reply(id,{kind="poll_reply",status="WAIT",detail="Awaiting all workers / start"});return end
  local p=step()
  if p.kind=="RELOCATE"and m.parkCap~=2 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker before relocating parks"});return end
  reply(id,{kind="poll_reply",status="GO",serial=S.serial,job=S.job,phase=p.kind,dx=p.dx,dz=p.dz,parkY=p.parkY,oldDone=oldVector()});return
 end
 local serial=C.integer(m.serial);assert(serial and serial>=1,"Invalid phase serial")
 if m.kind=="ack"then
  if serial<S.serial or S.complete then reply(id,{kind="ack_reply",serial=serial,status="OK"});return end
  assert(serial==S.serial and S.ready[id]~=nil,"Invalid barrier acknowledgement")
  local p=step();if p.kind=="LOAD"or p.kind=="CLEANUP"then assert((S.lastReleased[id]or 0)==serial,"Dock trip not released")end
  if not S.acks[id]then
   local count=C.integer(m.done);assert(count and count>=(S.progress[id]or 0)and count<=135248,"Invalid progress")
   S.progress[id]=count;S.acks[id]=true;persist()
  end
  advance()
  reply(id,{kind="ack_reply",serial=serial,status="OK"});return
 end
 local released=S.lastReleased[id]or 0
 if m.kind=="release"and serial<=released then reply(id,{kind="release_reply",serial=serial,status="OK"});return end
 assert(serial==S.serial and S.ready[id]~=nil and not S.acks[id],"Wrong dock phase")
 local p=step();assert(p.kind=="LOAD"or p.kind=="CLEANUP","Dock closed during group flight/build")
 if m.kind=="lease"then
  if not S.lease then
   if not queued[id]then queue[#queue+1]=id end;queued[id]=os.clock()
   while queue[1]and os.clock()-(queued[queue[1]]or 0)>20 do removeQueue(queue[1])end
   if queue[1]==id then
    if not pcall(M.list,S.pickup)then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Shared chest unavailable"});return end
    removeQueue(id);S.lease={id=id,serial=serial};S.supply=nil;persist()
   end
  elseif S.lease.id~=id then if not queued[id]then queue[#queue+1]=id end;queued[id]=os.clock()end
  reply(id,{kind="lease_reply",serial=serial,status=S.lease and S.lease.id==id and S.lease.serial==serial and"GRANTED"or"WAIT"});return
 end
 assert(S.lease and S.lease.id==id and S.lease.serial==serial,"No matching dock lease")
 if m.kind=="release"then
  assert(not S.supply or S.supply.status=="READY","Pending batch")
  if not S.supply then M.clearStage(S)else local contents=M.list(S.pickup);for i=1,16 do assert(not contents[i],"Staged materials still in dock")end end
  S.lastReleased[id]=serial;S.supply=nil;S.lease=nil;persist()
  reply(id,{kind="release_reply",serial=serial,status="OK"});return
 elseif m.kind=="recover"then
  local p=S.reports[id]
  assert(p and(p.status=="PAUSED"or p.status=="BLOCKED")and samePos(p.pos,S.dock),"Pause lease owner directly above dock")
  local _,amount=M.makeManifest(m.need,palette)
  assert(S.supply and M.same(S.supply.need,amount),"No matching manifest to recover")
  S.supply.status="PREP";persist();reply(id,{kind="recover_reply",serial=serial,status="OK"});return
 elseif m.kind=="supply"then
  local slots,amount=M.makeManifest(m.need,palette)
  if not S.supply then S.supply={need=amount,status="PREP"};persist()
  else assert(M.same(amount,S.supply.need),"Supply manifest changed")end
  if S.supply.status=="READY"then reply(id,{kind="supply_reply",serial=serial,status="READY",counts=M.validateDock(M.list(S.pickup),slots,true)});return end
  if S.supply.status=="PREP"then M.clearStage(S);S.supply.status="FILL";persist()end
  local missing,counts=M.fill(S,slots)
  if next(missing)then
   local names={};for k,q in pairs(missing)do names[#names+1]=q.." x "..palette[k].label end
   reply(id,{kind="supply_reply",serial=serial,status="WAIT",detail=table.concat(names,", "),counts=counts})
  else assert(M.same(counts,amount),"Supply mismatch");S.supply.status="READY";persist();reply(id,{kind="supply_reply",serial=serial,status="READY",counts=counts})end
 end
end
local function handle(id,m)
 if not indexOf(id)or type(m)~="table"then return end
 local ok,err=pcall(onMessage,id,m)
 if not ok then
  local kind=({ready="ready_reply",ack="ack_reply",lease="lease_reply",supply="supply_reply",release="release_reply",recover="recover_reply"})[m.kind]
  if kind then local msg=tostring(err);local retry=msg:find("Cannot list "..S.pickup,1,true)~=nil
   reply(id,{kind=kind,serial=m.serial,status=retry and"WAIT"or"ERROR",detail=retry and"Shared chest offline; waiting"or msg})end
 end
end
local function command(action)
 local accepted=true
 if action=="start"then
  if not S.complete and allReady()then S.active=true;S.waitingRegion=nil
  else accepted=false end
 elseif action=="pause"then S.active=false end
 if action=="start"or action=="pause"then persist()end
 if accepted then for _,id in ipairs(S.ids)do reply(id,{kind="command",action=action})end
 else print("Awaiting all eight ready workers or construction complete")end
 return accepted
end
local function remoteState()
 local total=baseline();local workers={}
 for i,id in ipairs(S.ids)do
  local p=S.reports[id]or{};local online=lastSeen[id]and os.clock()-lastSeen[id]<10
  local done=math.max(S.progress[id]or 0,p.done or 0);total=total+done
  workers[i]={id=id,done=done,status=not online and"OFFLINE"or(S.acks[id]and"SYNC WAIT"or(p.status or"READY")),detail=p.detail,fuel=p.fuel}
  if p.pos then workers[i].pos={x=p.pos.x,y=p.pos.y,z=p.pos.z}end
 end
 local r=S.job<=#G.jobs and G.region(S.origin,S.job)or nil
 return{kind="remote_reply",status="OK",lastNonce=S.remote.lastNonce,active=S.active,complete=S.complete,waitingRegion=S.waitingRegion or false,phase=S.complete and"COMPLETE"or step().kind,job=math.min(S.job,#G.jobs),jobs=#G.jobs,total=total,target=135248,cx=r and r.x/16,cz=r and r.z/16,workers=workers,dockID=S.lease and S.lease.id}
end
local function remoteHandle(id,m)
 if not S.remote or id~=S.remote.id or type(m)~="table"or m.key~=S.remote.key then return end
 local result
 if m.action=="start"or m.action=="pause"then
  local nonce=C.integer(m.nonce)
  if not nonce or nonce<1 or nonce<S.remote.lastNonce then result="STALE COMMAND"
  elseif nonce==S.remote.lastNonce then
   if m.action~=S.remote.lastAction then result="STALE COMMAND"else result=S.remote.lastResult or"ALREADY ACKNOWLEDGED"end
  else
   S.remote.lastNonce=nonce;S.remote.lastAction=m.action
   -- Commit nonce and requested state together before broadcasting start/pause.
   S.remote.lastResult=m.action=="start"and(S.complete or not allReady())and"WAIT FOR ALL WORKERS"or"APPLIED"
   local ok=command(m.action);result=ok and"APPLIED"or S.remote.lastResult
  end
 elseif m.action~="status"then return end
 local r=remoteState();r.request=m.request;r.result=result
 rednet.send(id,r,REMOTE)
end
local selected,mon=nil,peripheral.find("monitor");if mon then pcall(mon.setTextScale,1)end
local function draw(t)
 local w,h=t.getSize()
 local function row(y,s,fg,bg)
  if y<1 or y>h then return end
  t.setCursorPos(1,y);if t.isColor()then t.setTextColor(fg or colors.white);t.setBackgroundColor(bg or colors.black)end
  t.write((s..string.rep(" ",w)):sub(1,w))
 end
 local total=baseline();for _,id in ipairs(S.ids)do total=total+math.max(S.progress[id]or 0,S.reports[id]and S.reports[id].done or 0)end
 row(1," ECLIPSE LUNA | 3x3 CHUNK CONVOY",colors.white,colors.blue)
 row(2,("%d / 135248 blocks (%.2f%%)"):format(total,100*total/135248),colors.lime)
 local phase=S.complete and"COMPLETE"or step().kind
 row(3,(" Wave %d/%d | %s %s"):format(math.min(S.job,#G.jobs),#G.jobs,phase,S.waitingRegion and"LOAD 9 CHUNKS / S"or(S.active and""or"PAUSED")),colors.yellow)
 if S.job<=#G.jobs then local r=G.region(S.origin,S.job);row(4,(" Load chunks %d-%d / %d-%d"):format(r.x/16,r.x/16+2,r.z/16,r.z/16+2),colors.cyan)else row(4," Final dock cleanup",colors.cyan)end
 for y=5,h-2 do row(y,"")end
 for i,id in ipairs(S.ids)do local p=S.reports[id]or{};local online=lastSeen[id]and os.clock()-lastSeen[id]<10
  local status=not online and"OFFLINE"or(S.acks[id]and"SYNC WAIT"or(p.status or"READY"))
  row(i+4,("%d [%d] %-13s %d"):format(i,id,status,p.done or 0),online and(status=="BLOCKED"and colors.red or colors.cyan)or colors.orange)
 end
 local id=selected or(S.lease and S.lease.id);local p=id and S.reports[id]
 if p then local y=13;row(y," GPS "..id..": "..C.pos(p.pos),colors.lightGray);y=y+1;local txt=tostring(p.detail or p.status);while#txt>0 and y<=h-2 do row(y,txt:sub(1,w),colors.orange);txt=txt:sub(w+1);y=y+1 end end
 row(h-1," [S] START / RESUME  [P] PAUSE  [R] STATUS",colors.white,colors.blue)
 row(h," [1-8] DETAILS | [0] DOCK",colors.lightGray)
end
local function refresh()draw(term);if mon then pcall(draw,mon)end end
local function controls()
 while true do local e,a,x,y=os.pullEvent()
  if e=="char"then a=a:lower();if a=="s"then command("start")elseif a=="p"then command("pause")elseif a=="r"then command("status")elseif a=="0"then selected=nil elseif tonumber(a)then selected=S.ids[tonumber(a)]end;refresh()
  elseif e=="monitor_touch"and mon then local _,h=mon.getSize();if y==h-1 then if x<=19 then command("start")elseif x<=30 then command("pause")else command("status")end elseif y>=5 and y<=12 then selected=S.ids[y-4]end;refresh()end
 end
end
local function receive()
 while true do local id,m,proto=rednet.receive()
  if proto==C.proto then handle(id,m)
  elseif proto==REMOTE then pcall(remoteHandle,id,m)end
 end
end
local function timer()while true do refresh();sleep(2)end end
if rawget(_G,"LUNA_GROUP_TEST")then return{onMessage=handle,state=function()return S end,command=command,remoteHandle=remoteHandle}end
parallel.waitForAny(receive,controls,timer)
