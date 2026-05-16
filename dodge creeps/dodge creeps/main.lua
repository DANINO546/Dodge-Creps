display.setStatusBar(display.HiddenStatusBar)

local physics = require("physics")
physics.start()
physics.setGravity(0, 0)

pcall(function() system.activate("multitouch") end)

local CX, CY = display.contentCenterX, display.contentCenterY
local W, H   = display.contentWidth, display.contentHeight
math.randomseed(os.time())

local MUSIC_FILE = "Music.mp3"
local BG_FILE    = "clouds.png"
local HIT_FILE   = "hit.png"

local PLAYER_WALK1 = "playerGrey_walk1.png"
local PLAYER_WALK2 = "playerGrey_walk2.png"
local PLAYER_UP1   = "playerGrey_up1.png"
local PLAYER_UP2   = "playerGrey_up2.png"

local enemySets = {
  { "enemyFlyingAlt_1.png", "enemyFlyingAlt_2.png" },
  { "enemySwimming_1.png",  "enemySwimming_2.png"  },
  { "enemyWalking_1.png",    "enemyWalking_2.png"   },
}

local BG_SPEED = 38

local playerSpeed   = 320
local BULLET_SPEED  = 650

local FIRE_INTERVAL_MS = 180

local enemySpeedBase  = 85
local enemySpeedMax   = 340
local enemyAccel      = 240
local enemyReactDelay = 0.45

local SAFE_RADIUS  = 240
local IFRAME_TIME  = 1.0

local SPAWN_INTERVAL_MS = 3200
local MAX_ENEMIES = 6

local HUD_Y_LIMIT = 95
local LEFT_ZONE_MAX_X = W * 0.55
local JOY_RADIUS = 76
local JOY_DEADZONE = 7

local state = "menu"
local score = 0
local invincibleUntil = 0

-- [[ MEJORA: Variables para el Temporizador ]]
local GAME_DURATION = 90  -- Duración en segundos
local timeLeft = GAME_DURATION

-- [[ MEJORA: Variables para el Power-up ]]
local powerUp = nil
local speedBoostActive = false
local speedBoostUntil = 0
local SPEED_BOOST_DURATION = 5.0 -- Duración de 5 segundos
local SPEED_MULTIPLIER = 1.5     -- Incremento del 50%
local lastPowerUpSpawnScore = 0  -- Para controlar que no salgan infinitos power-ups juntos

local isSimulator = (system.getInfo("environment") == "simulator")

local menuGroup = display.newGroup()
local gameGroup = display.newGroup()
local uiGroup   = display.newGroup()
gameGroup.isVisible = false
uiGroup.isVisible = false

local musicHandle = audio.loadStream(MUSIC_FILE)
local musicChannel = 1

local function playMusic()
  if musicHandle then
    audio.stop(musicChannel)
    audio.play(musicHandle, { channel=musicChannel, loops=-1, fadein=350 })
  end
end

local function pauseMusic() audio.pause(musicChannel) end
local function resumeMusic() audio.resume(musicChannel) end

local function clamp(v,a,b)
  if v < a then return a end
  if v > b then return b end
  return v
end

local function dist2(ax,ay,bx,by)
  local dx, dy = bx-ax, by-ay
  return dx*dx + dy*dy
end

local function dist(ax,ay,bx,by)
  return math.sqrt(dist2(ax,ay,bx,by))
end

local function nowSec()
  return system.getTimer() / 1000
end

local function isInvincible()
  return nowSec() < invincibleUntil
end

local function setInvincible(seconds, player)
  invincibleUntil = nowSec() + seconds
  transition.cancel(player)
  player.alpha = 1
  transition.to(player, {
    time = 120,
    alpha = 0.35,
    iterations = math.floor(seconds*8),
    transition = easing.continuousLoop
  })
end

local function showGroup(g, v)
  if g and g.removeSelf then g.isVisible = v end
end

local menuBg = display.newImageRect(menuGroup, BG_FILE, W, H)
menuBg.x, menuBg.y = CX, CY

local title = display.newText({
  parent = menuGroup,
  text = "DODGE + AUTO-SHOOT",
  x = CX, y = 120,
  font = native.systemFontBold,
  fontSize = 34
})

local startBtn = display.newRoundedRect(menuGroup, CX, 230, 260, 56, 16)
startBtn:setFillColor(0.2, 0.85, 0.35)
local startLbl = display.newText(menuGroup, "INICIAR", startBtn.x, startBtn.y, native.systemFontBold, 22)

local creditsBtn = display.newRoundedRect(menuGroup, CX, 305, 260, 56, 16)
creditsBtn:setFillColor(0.2, 0.55, 0.95)
local creditsLbl = display.newText(menuGroup, "CRÉDITOS", creditsBtn.x, creditsBtn.y, native.systemFontBold, 22)

local quitBtn = display.newRoundedRect(menuGroup, CX, 380, 260, 56, 16)
quitBtn:setFillColor(0.95, 0.35, 0.35)
local quitLbl = display.newText(menuGroup, "SALIR", quitBtn.x, quitBtn.y, native.systemFontBold, 22)

creditsBtn:addEventListener("tap", function()
  native.showAlert(
    "Créditos",
    "Solar2D • Dodge + Auto-Shoot\nSprites: Godot Demo (Dodge the Creeps)\nMúsica: Music.mp3",
    { "OK" }
  )
  return true
end)

quitBtn:addEventListener("tap", function()
  native.showAlert("Salir", "En móvil puedes cerrar la app.\nEn simulador, cierra la ventana.", { "OK" })
  return true
end)

local bg1 = display.newImageRect(gameGroup, BG_FILE, W, H)
bg1.x, bg1.y = CX, CY
local bg2 = display.newImageRect(gameGroup, BG_FILE, W, H)
bg2.x, bg2.y = CX + W, CY

local scoreText = display.newText({
  parent = uiGroup,
  text = "Score: 0",
  x = 20, y = 28,
  font = native.systemFontBold,
  fontSize = 22
})
scoreText.anchorX = 0

-- [[ MEJORA: Texto del temporizador en el HUD ]]
local timerText = display.newText({
  parent = uiGroup,
  text = "Tiempo: 90",
  x = CX - 30, y = 28,
  font = native.systemFontBold,
  fontSize = 22
})
timerText.anchorX = 0.5

local infoText = display.newText({
  parent = uiGroup,
  text = "",
  x = CX, y = 70,
  font = native.systemFontBold,
  fontSize = 20
})

local pauseBtn = display.newRoundedRect(uiGroup, W - 60, 32, 110, 44, 12)
pauseBtn:setFillColor(0.15, 0.15, 0.15)
local pauseLbl = display.newText(uiGroup, "PAUSA", pauseBtn.x, pauseBtn.y, native.systemFontBold, 16)

local overShade = display.newRect(uiGroup, CX, CY, W, H)
overShade:setFillColor(0, 0, 0, 0.65)
overShade.isVisible = false

local overTitle = display.newText({
  parent = uiGroup,
  text = "GAME OVER",
  x = CX, y = CY - 70,
  font = native.systemFontBold,
  fontSize = 42
})
overTitle.isVisible = false

local restartBtn = display.newRoundedRect(uiGroup, CX, CY + 10, 240, 56, 16)
restartBtn:setFillColor(0.2, 0.85, 0.35)
restartBtn.isVisible = false
local restartLbl = display.newText(uiGroup, "REINICIAR", restartBtn.x, restartBtn.y, native.systemFontBold, 22)
restartLbl.isVisible = false

local menuBtn = display.newRoundedRect(uiGroup, CX, CY + 82, 240, 56, 16)
menuBtn:setFillColor(0.2, 0.55, 0.95)
menuBtn.isVisible = false
local menuLbl = display.newText(uiGroup, "MENÚ", menuBtn.x, menuBtn.y, native.systemFontBold, 22)
menuLbl.isVisible = false

local function showGameOverUI(show)
  overShade.isVisible = show
  overTitle.isVisible = show
  restartBtn.isVisible = show
  restartLbl.isVisible = show
  menuBtn.isVisible = show
  menuLbl.isVisible = show
end

local player = display.newGroup()
gameGroup:insert(player)

local pWalk1 = display.newImageRect(player, PLAYER_WALK1, 64, 64)
local pWalk2 = display.newImageRect(player, PLAYER_WALK2, 64, 64)
local pUp1   = display.newImageRect(player, PLAYER_UP1,   64, 64)
local pUp2   = display.newImageRect(player, PLAYER_UP2,   64, 64)

pWalk1.isVisible, pWalk2.isVisible = false, false
pUp1.isVisible,   pUp2.isVisible   = true, false

player.x, player.y = CX, CY + 120
player.myName = "player"
physics.addBody(player, "kinematic", { radius=18, isSensor=true })

local pvx, pvy = 0, 0
local moving = false
local playerAnimT = 0
local playerFrame = 1

local function setPlayerFrame(mode, frame)
  pWalk1.isVisible = (mode=="walk" and frame==1)
  pWalk2.isVisible = (mode=="walk" and frame==2)
  pUp1.isVisible   = (mode=="up"   and frame==1)
  pUp2.isVisible   = (mode=="up"   and frame==2)
end

local joystick = display.newGroup()
uiGroup:insert(joystick)
joystick.isVisible = false

local joyBase = display.newCircle(joystick, 0, 0, JOY_RADIUS)
joyBase:setFillColor(0.2, 0.2, 0.2, 0.35)
joyBase.strokeWidth = 3
joyBase:setStrokeColor(1, 1, 1, 0.25)

local joyKnob = display.newCircle(joystick, 0, 0, JOY_RADIUS * 0.45)
joyKnob:setFillColor(1, 1, 1, 0.25)
joyKnob.strokeWidth = 2
joyKnob:setStrokeColor(1, 1, 1, 0.35)

local moveTouch = false
local joyCX, joyCY = 0, 0

local function hideJoystick()
  joystick.isVisible = false
  moveTouch = false
  pvx, pvy = 0, 0
  moving = false
  joyKnob.x, joyKnob.y = 0, 0
end

local function updateMoveFromJoystick(px, py)
  local dx, dy = px - joyCX, py - joyCY
  local len = math.sqrt(dx*dx + dy*dy)

  if len < JOY_DEADZONE then
    pvx, pvy = 0, 0
    moving = false
    joyKnob.x, joyKnob.y = 0, 0
    return
  end

  local nx, ny = dx / len, dy / len
  local clamped = math.min(len, JOY_RADIUS)
  joyKnob.x, joyKnob.y = nx * clamped, ny * clamped

  local power = clamped / JOY_RADIUS
  
  -- [[ MEJORA: Aplicar el multiplicador de velocidad si el power-up está activo ]]
  local currentSpeed = playerSpeed
  if speedBoostActive then
    currentSpeed = playerSpeed * SPEED_MULTIPLIER
  end

  pvx = nx * currentSpeed * power
  pvy = ny * currentSpeed * power
  moving = true
end

-- [[ MEJORA: Función para generar el Power-up en el mapa ]]
local function spawnPowerUp()
  -- Si ya hay uno en pantalla, no creamos otro
  if powerUp then return end

  powerUp = display.newCircle(gameGroup, math.random(40, W-40), math.random(120, H-60), 15)
  powerUp:setFillColor(1, 0.9, 0) -- Color Amarillo destellante
  powerUp.strokeWidth = 3
  powerUp:setStrokeColor(1, 1, 1)
  powerUp.myName = "powerup"
  
  physics.addBody(powerUp, "dynamic", { radius=15, isSensor=true })
  powerUp.gravityScale = 0

  -- Animación simple de pulsación para que resalte
  transition.to(powerUp, { time=400, xScale=1.3, yScale=1.3, iterations=0, transition=easing.continuousLoop })
end

-- [[ MEJORA: Función para limpiar el power-up de la pantalla ]]
local function removePowerUp()
  if powerUp then
    transition.cancel(powerUp)
    display.remove(powerUp)
    powerUp = nil
  end
end

local enemies = {}

local function enemyApplySkin(enemyObj)
  local chosen = enemySets[math.random(#enemySets)]
  enemyObj.img1.fill = { type="image", filename=chosen[1] }
  enemyObj.fill = { type="image", filename=chosen[2] }
  enemyObj.frame = 1
  enemyObj.img1.isVisible, enemyObj.img2.isVisible = true, false
end

local function enemyToggleFrame(enemyObj)
  enemyObj.frame = (enemyObj.frame == 1) and 2 or 1
  enemyObj.img1.isVisible = (enemyObj.frame == 1)
  enemyObj.img2.isVisible = (enemyObj.frame == 2)
end

local function enemyTeleport(enemyObj)
  local tries = 0
  local x, y
  repeat
    x = math.random(40, W-40)
    y = math.random(110, H-60)
    tries = tries + 1
  until dist(x,y, player.x, player.y) > SAFE_RADIUS or tries > 100

  enemyObj.group:setLinearVelocity(0,0)
  enemyObj.group.angularVelocity = 0
  enemyObj.group.x, enemyObj.group.y = x, y

  enemyApplySkin(enemyObj)

  enemyObj.canChase = false
  enemyObj.speedCurrent = 0
  enemyObj.chaseEnableAt = system.getTimer() + math.floor(enemyReactDelay*1000)
end

local function createEnemy()
  local g = display.newGroup()
  gameGroup:insert(g)

  local img1 = display.newImageRect(g, enemySets[1][1], 64, 64)
  local img2 = display.newImageRect(g, enemySets[1][2], 64, 64)
  img1.isVisible, img2.isVisible = true, false

  g.myName = "mob"
  physics.addBody(g, "dynamic", { radius=18, isSensor=true })
  g.isFixedRotation = true

  local obj = {
    group = g,
    img1 = img1,
    img2 = img2,
    frame = 1,
    animT = 0,
    pendingTeleport = true,
    canChase = false,
    chaseEnableAt = 0,
    speedTarget = enemySpeedBase,
    speedCurrent = 0,
  }

  enemyApplySkin(obj)
  enemyTeleport(obj)
  obj.pendingTeleport = false

  enemies[#enemies+1] = obj
end

local function updateAllEnemyTargets()
  local target = enemySpeedBase + math.floor(score * 3)
  target = math.min(target, enemySpeedMax)
  for i=1,#enemies do
    enemies[i].speedTarget = target
  end
end

local function ensureEnemyCount()
  if #enemies < 1 then
    createEnemy()
  end
end

local bullets = {}

local function removeBullet(b)
  for i=#bullets,1,-1 do
    if bullets[i] == b then
      table.remove(bullets, i)
      break
    end
  end
  display.remove(b)
end

local function shootAt(tx, ty)
  if state ~= "playing" then return end

  local b = display.newImageRect(gameGroup, HIT_FILE, 54, 18)
  b.x, b.y = player.x, player.y - 8
  b.myName = "bullet"

  physics.addBody(b, "dynamic", { isSensor=true })
  b.isBullet = true
  b.isFixedRotation = true
  b.gravityScale = 0

  local dx, dy = (tx - b.x), (ty - b.y)
  local len = math.sqrt(dx*dx + dy*dy)
  if len == 0 then len = 1 end
  dx, dy = dx/len, dy/len

  b.rotation = math.deg(math.atan2(dy, dx))
  b:setLinearVelocity(dx * BULLET_SPEED, dy * BULLET_SPEED)

  bullets[#bullets+1] = b
end

local function nearestEnemy()
  local best, bestD = nil, nil
  for i=1,#enemies do
    local e = enemies[i]
    if e and e.group and e.group.removeSelf then
      local d = dist2(player.x, player.y, e.group.x, e.group.y)
      if (not bestD) or d < bestD then
        bestD = d
        best = e
      end
    end
  end
  return best
end

local fireTimer = nil

local function startAutoFire()
  if fireTimer then return end
  fireTimer = timer.performWithDelay(FIRE_INTERVAL_MS, function()
    if state ~= "playing" then return end
    local e = nearestEnemy()
    if e and e.group then
      shootAt(e.group.x, e.group.y)
    end
  end, 0)
end

local function stopAutoFire()
  if fireTimer then
    timer.cancel(fireTimer)
    fireTimer = nil
  end
end

local spawnTimer = nil

local function startSpawner()
  if spawnTimer then return end
  spawnTimer = timer.performWithDelay(SPAWN_INTERVAL_MS, function()
    if state ~= "playing" then return end
    if #enemies < MAX_ENEMIES then
      createEnemy()
      updateAllEnemyTargets()
    end
  end, 0)
end

local function stopSpawner()
  if spawnTimer then
    timer.cancel(spawnTimer)
    spawnTimer = nil
  end
end

local inputPad = display.newRect(uiGroup, CX, CY, W, H)
inputPad.isVisible = false
inputPad.isHitTestable = true
inputPad:toBack()
pauseBtn:toFront(); pauseLbl:toFront()

inputPad:addEventListener("touch", function(event)
  if state ~= "playing" then return false end
  if event.y < HUD_Y_LIMIT then return false end

  local isLeft = event.x <= LEFT_ZONE_MAX_X

  if event.phase == "began" then
    if isLeft then
      moveTouch = true
      joyCX, joyCY = event.x, event.y
      joystick.isVisible = true
      joystick.x, joystick.y = joyCX, joyCY
      joyKnob.x, joyKnob.y = 0, 0
      updateMoveFromJoystick(event.x, event.y)
      return true
    end
    return true
  elseif event.phase == "moved" then
    if isLeft and moveTouch then
      updateMoveFromJoystick(event.x, event.y)
      return true
    end
    return true
  elseif event.phase == "ended" or event.phase == "cancelled" then
    if isLeft then
      hideJoystick()
      return true
    end
    return true
  end

  return false
end)

local key = { up=false, down=false, left=false, right=false }

if isSimulator then
  Runtime:addEventListener("key", function(event)
    local down = (event.phase == "down")

    if event.keyName == "w" or event.keyName == "up" then key.up = down end
    if event.keyName == "s" or event.keyName == "down" then key.down = down end
    if event.keyName == "a" or event.keyName == "left" then key.left = down end
    if event.keyName == "d" or event.keyName == "right" then key.right = down end

    return false
  end)
end

local function setPaused(paused)
  if paused then
    state = "paused"
    physics.pause()
    stopAutoFire()
    stopSpawner()
    pauseMusic()
    infoText.text = "PAUSA"
    hideJoystick()
  else
    state = "playing"
    physics.start()
    startAutoFire()
    startSpawner()
    resumeMusic()
    infoText.text = ""
  end
end

pauseBtn:addEventListener("tap", function()
  if state == "playing" then setPaused(true)
  elseif state == "paused" then setPaused(false) end
  return true
end)

local function gameOver()
  if state == "gameover" then return end
  state = "gameover"
  physics.pause()
  stopAutoFire()
  stopSpawner()
  pauseMusic()
  infoText.text = ""
  showGameOverUI(true)
  hideJoystick()
  
  -- [[ MEJORA: Asegurar que los efectos visuales del boost terminen al perder ]]
  speedBoostActive = false
end

local function clearEnemies()
  for i=#enemies,1,-1 do
    local e = enemies[i]
    if e and e.group and e.group.removeSelf then
      display.remove(e.group)
    end
    table.remove(enemies, i)
  end
end

local function resetWorld()
  for i=#bullets,1,-1 do
    removeBullet(bullets[i])
  end
  bullets = {}

  clearEnemies()
  
  -- [[ MEJORA: Remover el power-up residual de la partida anterior ]]
  removePowerUp()

  score = 0
  scoreText.text = "Score: 0"
  infoText.text = ""
  
  -- [[ MEJORA: Resetear el temporizador ]]
  timeLeft = GAME_DURATION
  timerText.text = "Tiempo: " .. timeLeft
  timerText:setFillColor(1, 1, 1)
  
  -- [[ MEJORA: Resetear variables del power-up ]]
  speedBoostActive = false
  lastPowerUpSpawnScore = 0

  player.x, player.y = CX, CY + 120
  pvx, pvy = 0, 0
  moving = false
  playerAnimT = 0
  playerFrame = 1
  setPlayerFrame("up", 1)
  hideJoystick()

  createEnemy()
  createEnemy()
  updateAllEnemyTargets()

  showGameOverUI(false)
  physics.start()
  resumeMusic()
  state = "playing"

  setInvincible(IFRAME_TIME, player)
  startAutoFire()
  startSpawner()
end

-- [[ MEJORA: El botón de Reiniciar (Reintentar) ya llama correctamente a restablecer el mundo ]]
restartBtn:addEventListener("tap", function() resetWorld(); return true end)

menuBtn:addEventListener("tap", function()
  physics.start()
  stopAutoFire()
  stopSpawner()
  
  -- [[ MEJORA: Limpiar power-up si se vuelve al menú ]]
  removePowerUp()
  
  state = "menu"
  showGameOverUI(false)
  showGroup(gameGroup, false)
  showGroup(uiGroup, false)
  showGroup(menuGroup, true)
  resumeMusic()
  return true
end)

Runtime:addEventListener("collision", function(event)
  if event.phase ~= "began" then return end
  if state ~= "playing" then return end

  local a, b = event.object1, event.object2

  if (a.myName=="bullet" and b.myName=="mob") or (a.myName=="mob" and b.myName=="bullet") then
    local bullet = (a.myName=="bullet") and a or b
    local mob    = (a.myName=="mob") and a or b

    if bullet._dead then return end
    bullet._dead = true

    timer.performWithDelay(1, function()
      if bullet and bullet.removeSelf then removeBullet(bullet) end

      score = score + 1
      scoreText.text = "Score: " .. score

      for i=1,#enemies do
        if enemies[i].group == mob then
          enemies[i].pendingTeleport = true
          break
        end
      end

      updateAllEnemyTargets()
    end)

    return
  end

  if (a.myName=="player" and b.myName=="mob") or (a.myName=="mob" and b.myName=="player") then
    if isInvincible() then return end
    gameOver()
    return
  end
  
  -- [[ MEJORA: Detección de colisión entre el jugador y el Power-up ]]
  if (a.myName=="player" and b.myName=="powerup") or (a.myName=="powerup" and b.myName=="player") then
    speedBoostActive = true
    speedBoostUntil = nowSec() + SPEED_BOOST_DURATION
    infoText.text = "BOOST!"
-- Esto le cambia el color a todos los sprites guardados dentro del grupo del jugador
  for i = 1, player.numChildren do
      player[i]:setFillColor(0.3, 1, 0.8)
  end-- Cambia el tono del jugador temporalmente
    
    -- Remover el objeto power-up de forma segura
    timer.performWithDelay(1, function()
      removePowerUp()
    end)
    return
  end
end)

local lastTime = system.getTimer()
-- [[ MEJORA: Variable para acumular delta-time y restar el segundo exacto ]]
local timerAccumulator = 0 

Runtime:addEventListener("enterFrame", function()
  local now = system.getTimer()
  local dt = (now - lastTime) / 1000
  lastTime = now

  if state == "menu" then return end
  if state ~= "playing" then return end

  -- [[ MEJORA: Gestión y descuento del temporizador de 90 segundos ]]
  timerAccumulator = timerAccumulator + dt
  if timerAccumulator >= 1.0 then
    timerAccumulator = timerAccumulator - 1.0
    timeLeft = timeLeft - 1
    timerText.text = "Tiempo: " .. timeLeft
    
    -- Alerta visual si queda poco tiempo
    if timeLeft <= 10 then
      timerText:setFillColor(1, 0.2, 0.2)
    end
    
    -- Fin del juego si el tiempo llega a 0
    if timeLeft <= 0 then
      gameOver()
      return
    end
  end

  -- [[ MEJORA: Control de la duración del Power-up de velocidad ]]
  if speedBoostActive and nowSec() >= speedBoostUntil then
    speedBoostActive = false
    for i = 1, player.numChildren do
    player[i]:setFillColor(1, 1, 1)
    end -- Restablece color original del jugador
    if infoText.text == "BOOST!" then infoText.text = "" end
  end

  -- [[ MEJORA: Probabilidad de spawnear un power-up basado en puntuación cada 7 puntos ]]
  if score > 0 and score % 7 == 0 and lastPowerUpSpawnScore ~= score then
    lastPowerUpSpawnScore = score
    if math.random(1, 100) <= 60 then -- 60% de probabilidad de aparecer al cumplir el puntaje
      spawnPowerUp()
    end
  end

  bg1.x = bg1.x - BG_SPEED * dt
  bg2.x = bg2.x - BG_SPEED * dt
  if bg1.x <= -W/2 then bg1.x = bg2.x + W end
  if bg2.x <= -W/2 then bg2.x = bg1.x + W end

  if isSimulator and not joystick.isVisible then
    local kx, ky = 0, 0
    if key.left  then kx = kx - 1 end
    if key.right then kx = kx + 1 end
    if key.up    then ky = ky - 1 end
    if key.down  then ky = ky + 1 end
    if kx ~= 0 or ky ~= 0 then
      local len = math.sqrt(kx*kx + ky*ky)
      kx, ky = kx/len, ky/len
      
      -- [[ MEJORA: Aplicar velocidad multiplicada en los controles del Simulador ]]
      local currentSpeed = playerSpeed
      if speedBoostActive then
        currentSpeed = playerSpeed * SPEED_MULTIPLIER
      end
      
      pvx, pvy = kx * currentSpeed, ky * currentSpeed
      moving = true
    end
  end

  player.x = clamp(player.x + pvx*dt, 30, W-30)
  player.y = clamp(player.y + pvy*dt, 110, H-30)

  playerAnimT = playerAnimT + dt
  if moving then
    if playerAnimT >= 0.12 then
      playerAnimT = 0
      playerFrame = (playerFrame==1) and 2 or 1
      setPlayerFrame("walk", playerFrame)
    end
  else
    if playerAnimT >= 0.25 then
      playerAnimT = 0
      playerFrame = (playerFrame==1) and 2 or 1
      setPlayerFrame("up", playerFrame)
    end
  end

  local nowMs = system.getTimer()

  for i=1,#enemies do
    local e = enemies[i]

    if e.pendingTeleport then
      e.pendingTeleport = false
      enemyTeleport(e)
      setInvincible(0.25, player)
    end

    if nowMs >= e.chaseEnableAt then
      e.canChase = true
    end

    if e.canChase then
      if e.speedCurrent < e.speedTarget then
        e.speedCurrent = math.min(e.speedTarget, e.speedCurrent + enemyAccel * dt)
      end

      local dx, dy = player.x - e.group.x, player.y - e.group.y
      local len = math.sqrt(dx*dx + dy*dy)
      if len > 0 then
        dx, dy = dx/len, dy/len
        e.group:setLinearVelocity(dx * e.speedCurrent, dy * e.speedCurrent)
      end
    else
      e.group:setLinearVelocity(0,0)
    end

    e.animT = e.animT + dt
    if e.animT >= 0.18 then
      e.animT = 0
      enemyToggleFrame(e)
    end
  end

  for i=#bullets,1,-1 do
    local bl = bullets[i]
    if (not bl) or (bl.removeSelf == nil) then
      table.remove(bullets, i)
    else
      if bl.x < -140 or bl.x > W+140 or bl.y < -140 or bl.y > H+140 then
        removeBullet(bl)
      end
    end
  end
end)

local function startGame()
  state = "playing"
  showGroup(menuGroup, false)
  showGroup(gameGroup, true)
  showGroup(uiGroup, true)
  showGameOverUI(false)

  score = 0
  scoreText.text = "Score: 0"
  infoText.text = ""
  
  -- [[ MEJORA: Inicializar temporizador al empezar la partida nueva ]]
  timeLeft = GAME_DURATION
  timerText.text = "Tiempo: " .. timeLeft
  timerText:setFillColor(1, 1, 1)
  timerAccumulator = 0
  
  -- [[ MEJORA: Inicializar variables de Power-up ]]
  speedBoostActive = false
  lastPowerUpSpawnScore = 0
  removePowerUp()

  player.x, player.y = CX, CY + 120
  pvx, pvy = 0, 0
  moving = false
  playerFrame = 1
  setPlayerFrame("up", 1)
  hideJoystick()

  clearEnemies()
  createEnemy()
  createEnemy()
  updateAllEnemyTargets()

  physics.start()
  playMusic()

  setInvincible(IFRAME_TIME, player)
  startAutoFire()
  startSpawner()
end

startBtn:addEventListener("tap", function()
  startGame()
  return true
end)

showGameOverUI(false)
playMusic()