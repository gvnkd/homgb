{-# LANGUAGE OverloadedStrings #-}

module Homgb.State where

import qualified Data.Map.Strict as Map
import Graphics.GL (GLuint)
import Control.Concurrent.STM.TVar (TVar, newTVarIO, readTVarIO)
import Data.Time.Clock.POSIX (POSIXTime)
import Data.Word (Word32)

import Homgb.Backend (Backend)
import Homgb.Bar (BarState, newBarState)
import Homgb.Battery (BatteryEnv)
import Homgb.Config (Config(..))
import Homgb.HdrTune (HdrTune, newHdrTune)
import Homgb.Keyboard (KbUi)
import Homgb.Monitors (Monitor)
import Homgb.Notifications.Daemon (NotifyState(..))
import Homgb.Surface (Surfaces)
import Homgb.Theme (Theme)
import Homgb.Tray (TrayEnv)
import Homgb.Volume (VolumeEnv)

data AppState = AppState
  { appBackend :: Backend
    -- ^ platform seam (design_docs/wayland.md): every X/Wayland
    -- touchpoint reaches the render loop through this record
  , appNotify :: TVar NotifyState
  , appTextures :: TVar (Map.Map Int GLuint)
    -- ^ GL textures for notification images, keyed by notiId
  , appHeights :: TVar (Map.Map Int Float)
    -- ^ Last measured popup heights, keyed by notiId (stacking layout)
  , appTray :: TrayEnv
  , appKeyboard :: Maybe KbUi
    -- ^ the keyboard indicator/control slice (xcb-backed on X11,
    -- WM-signal-backed on Wayland)
  , appBattery :: Maybe BatteryEnv
    -- ^ sysfs battery slice (bar.battery); Nothing when disabled or
    -- the node has no battery — no widget, no deadline then
  , appVolume :: Maybe VolumeEnv
    -- ^ PipeWire volume slice (volume.*): state TVar + OSD deadline;
    -- Nothing when disabled or no PipeWire server
  , appSurfaces :: Surfaces
  , appScreenSize :: (Int, Int)
    -- ^ primary X screen size, fallback monitor geometry
  , appMonitors :: TVar [Monitor]
    -- ^ Xinerama monitor list (single entry on single-screen setups);
    -- a TVar because the render loop re-reads it on SDL display-change
    -- events and on a slow safety poll (wlr-randr scale changes shrink
    -- the logical output — every geometry consumer must see the new
    -- list on the next render)
  , appPointer :: TVar (Int, Int)
    -- ^ last polled pointer root coordinates (for follow-mouse)
  , appPointerProbe :: TVar POSIXTime
    -- ^ last HOMGB_PTRDEBUG probe timestamp (rate limiter)
  , appBar :: TVar BarState
    -- ^ cached EWMH desktop/workspace state (bar section)
  , appHdrTune :: Maybe HdrTune
    -- ^ live HDR ITM tuning widget state (bar.hdr-tune; Nothing on
    -- X11 or without XDG_RUNTIME_DIR)
  , appBarDirty :: TVar Bool
    -- ^ set by the X event listener (startBarEvents): EWMH state
    -- changed; the frame loop re-reads it and clears the flag
  , appBarTick :: TVar POSIXTime
    -- ^ last EWMH re-read (fallback re-sync every 5s)
  , appStrut :: TVar (Maybe (Int, Int, Int))
    -- ^ last _NET_WM_STRUT_PARTIAL written for the bar (depth, x0,
    -- x1); writes are suppressed while unchanged because each write
    -- re-runs the WM's avoidStruts
  , appTheme :: Theme
  , appCenterVisible :: TVar Bool
    -- ^ notification center panel visibility (DBus ToggleCenter)
  , appUserEvent :: Word32
    -- ^ registered SDL_EVENT_USER type: DBus/X threads push it to
    -- wake the render loop out of its timed wait (render-on-wake)
  , appWake :: IO ()
    -- ^ push a user event on the SDL queue (see appUserEvent)
  }

initialAppState :: Backend -> TVar NotifyState -> TrayEnv -> Maybe KbUi
                -> Maybe BatteryEnv -> Maybe VolumeEnv
                -> Surfaces -> (Int, Int) -> [Monitor] -> Theme -> TVar Bool
                -> TVar Bool -> Word32 -> IO () -> IO AppState
initialAppState backend tState tray kb bat vol surfaces screenSize monitors theme centerVisible barDirty userEv wake = do
  textures <- newTVarIO Map.empty
  heights <- newTVarIO Map.empty
  mons <- newTVarIO monitors
  pointer <- newTVarIO (0, 0)
  pointerProbe <- newTVarIO 0
  bar <- newBarState
  barTick <- newTVarIO 0
  strut <- newTVarIO Nothing
  state0 <- readTVarIO tState
  hdrTune <- if configBarHdrTune (notiConfig state0) then newHdrTune
    else return Nothing
  return AppState
    { appBackend = backend
    , appNotify = tState
    , appTextures = textures
    , appHeights = heights
    , appTray = tray
    , appKeyboard = kb
    , appBattery = bat
    , appVolume = vol
    , appSurfaces = surfaces
    , appScreenSize = screenSize
    , appMonitors = mons
    , appPointer = pointer
    , appPointerProbe = pointerProbe
    , appBar = bar
    , appHdrTune = hdrTune
    , appBarDirty = barDirty
    , appBarTick = barTick
    , appStrut = strut
    , appTheme = theme
    , appCenterVisible = centerVisible
    , appUserEvent = userEv
    , appWake = wake
    }
