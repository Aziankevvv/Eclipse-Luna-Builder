-- One-command bootstrap for a NEW Eclipse Luna Group worker.
-- wget run <URL> HOST_ID
local args={...}
local host=tonumber(args[1] or "6945")
assert(turtle and host and host>=0 and host%1==0,"Run on a Turtle: install HOST_ID")
local path="luna_group_worker.lua"
local state="luna_group_worker_state"
local function existsState()return fs.exists(state..".a")or fs.exists(state..".b")end
local function read(p)
 local f=assert(fs.open(p,"rb"),"Cannot read "..p)
 local data=f.readAll();f.close();return data
end
local function write(p,data)
 local f=assert(fs.open(p,"wb"),"Cannot write "..p)
 for i=1,#data,8192 do f.write(data:sub(i,i+8191));sleep(0)end
 f.close();assert(read(p)==data,"File verification failed: "..p)
end
local boot='sleep(5)\nwhile true do\n shell.run("luna_group_worker","auto")\n sleep(10)\nend\n'
assert(not fs.exists("luna_fleet_worker.lua"),"Existing fleet worker: use host updateworkers")
assert(not fs.exists("startup")and not fs.exists("startup.lua")or fs.exists("startup.lua")and read("startup.lua")==boot and not fs.exists("startup"),"Existing startup program: keep it and configure manually")
if not existsState()then
 local url="https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/luna_group_worker.lua"
 if not fs.exists(path)then
  local h,err=http.get(url,nil,true);assert(h,"Worker download failed: "..tostring(err))
  local data=h.readAll();h.close()
  assert(type(data)=="string"and #data>100000 and data:find("expand64From",1,true)and load(data,"@worker"),"64-worker release not available; try again")
  assert(not fs.exists(path..".install"),"Remove incomplete .install file before retry")
  write(path..".install",data);fs.move(path..".install",path)
 else
  local data=read(path);assert(data:find("expand64From",1,true)and load(data,"@worker"),"Existing worker is not the 64-worker version")
 end
 -- Accept a single starting coal block in any slot. No arbitrary
 -- inventory items are consumed, and no existing worker is refueled.
 local level=turtle.getFuelLevel()
 if level~="unlimited" then
  for i=1,16 do
   local it=turtle.getItemDetail(i)
   if it and it.name=="minecraft:coal_block" and it.count==1 then
    turtle.select(i);assert(turtle.refuel(1),"Starting coal block could not be consumed");break
   end
  end
 end
 -- No new state is created until the host confirms the actual GPS park.
 os.setComputerLabel("Eclipse-Luna-"..os.getComputerID())
 print("Registering NEW worker with host "..host)
 shell.run("luna_group_worker","setup",tostring(host),"NEW")
 assert(existsState(),"Setup not confirmed. Resolve displayed issue and rerun installer.")
else
 assert(fs.exists(path),"Checkpoint exists but worker program is missing. Restore existing worker.")
end
if not fs.exists("startup.lua")then write("startup.lua",boot)end
print("Worker and startup installed. Rebooting...")
sleep(1);os.reboot()
