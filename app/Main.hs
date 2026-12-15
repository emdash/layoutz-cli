-- Copyright (c) 2026, emdash
--
-- Redistribution and use in source and binary forms, with or without
-- modification, are permitted provided that the following conditions are met:
--
--     * Redistributions of source code must retain the above copyright
--       notice, this list of conditions and the following disclaimer.
--
--     * Redistributions in binary form must reproduce the above
--       copyright notice, this list of conditions and the following
--       disclaimer in the documentation and/or other materials provided
--       with the distribution.
--
--     * Neither the name of the copyright holder nor the names of its
--       contributors may be used to endorse or promote products derived
--       from this software without specific prior written permission.
--
-- THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
-- "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
-- LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
-- A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
-- HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
-- SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
-- LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
-- DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
-- THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
-- (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
-- OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

{-# LANGUAGE OrPatterns #-}
{-# LANGUAGE OverloadedRecordDot #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE PatternSynonyms #-}
{-# LANGUAGE RecordWildCards #-}
{-# LANGUAGE ViewPatterns #-}

module Main (main) where

-- 3rd Party
import Layoutz
import Data.Text qualified as T
import Text.JSON
import Data.Either

-- Stdlib

import Control.Applicative
import Control.Exception
import Control.Monad(forM_)
import System.Environment
import System.Exit
import System.IO
import System.Posix.Types
import System.Posix.IO
import System.Posix.Process

-- * Pattern DSL to make this all a bit less tedious. *************************

-- | Shorthand match for an expected floating point number
pattern F :: Double -> JSValue
pattern F x <- JSRational _ (fromRational -> x)

-- | Shorthand match for an expected integer
pattern I :: Integral a => a -> JSValue
pattern I x <- JSRational False (fromInteger . round -> x)

-- XXX: I'm sure this will be needed but commented for now to suppress warning.
-- -- | Shorthand match for expected boolean
-- pattern B :: Bool -> JSValue
-- pattern B b <- JSBool b

-- | Shorthand match for expected string
pattern S :: String -> JSValue
pattern S s <- JSString (fromJSString -> s)

-- | Shorthand match for an expected array
pattern A :: [JSValue] -> JSValue
pattern A a <- JSArray a

-- | Shorthand match for a prefix "function", i.e. abusing JSON lists
-- as S-expressions.
pattern Fn :: String -> [JSValue] -> JSValue
pattern Fn fn args <- A (S fn : args)

-- | Shorthand match for a unary "function".
pattern Un :: String -> JSValue -> JSValue
pattern Un fn arg <- Fn fn [arg]

-- | Shorthand match for a binary "function".
pattern Bn :: String -> JSValue -> JSValue -> JSValue
pattern Bn fn a1 a2 <- Fn fn [a1, a2]

-- * Helpers ******************************************************************

-- | Collect pairs of strings into a list of pairs. Used for argument parsing.
collectPairs :: [String] -> [(String, String)]
collectPairs [] = []
collectPairs [_] = error "Odd number of items!"
collectPairs (v : l : items) = (v, l) : (collectPairs items)

-- | Flipped ternary function application, swaps first and third arguments.
infixl 8 <-->
(<-->) :: (a -> b -> c -> d) -> c -> b -> a -> d
(<-->) f c b a = f a b c

-- | Map over a list of JSON values
list :: (JSValue -> a) -> [JSValue] -> [a]
list f = (f <$>)

-- | Pull an integer out of a JSON value.
int :: Integral a => JSValue -> a
int (I x) = x
int err   = error $ "Not Integral: " ++ encode err

-- | Pull a float out of a JSON value.
float :: JSValue -> Double
float (F x) = x
float err = error $ "Not a Float: " ++ encode err

-- | Pull a string out of a JSON value.
str :: JSValue -> String
str (S s) = s
str err   = error $ "Not a String: " ++ encode err

-- | Try to extract pairs of values from arbitrary JSON.
-- Use with helpers above.
pair :: (JSValue -> a) -> (JSValue -> b) -> JSValue -> (a, b)
pair f g (A [x, y]) = (f x, g y)
pair _ _ bad        = error $ "Not A Pair:" ++ encode bad

-- | Try to extract a 2D grid of view from arbitrary JSON.
grid :: (JSValue -> a) -> [JSValue] -> [[a]]
grid _ []           = []
grid f (A row' : t) = (f <$> row') : grid f t
grid _ _            = error $ "Not Grid Shaped"

-- * Event Machinery **********************************************************

-- | Actions are a class.
--
-- We have different actions allowed depending on the mode we're running.
--
-- This is directed by the action parameter.
class Action a where
  action :: JSValue -> a

instance Action String where
  action _ = error "Not Implemented"

-- | For the Exec action, whether to handle control to the terminal.
--
-- Silent: do not hand control of the terminal
-- Interactive: give control of the terminal to the subprocess.
data ExecMode = Silent | Interactive

-- | Actions for form mode.
--
-- These are analagous to the actions offered by FZF.
--
-- Accept: print out a record
data FormAction
  = Accept
  | Cancel
  | Exec ExecMode [String]
  | FMsg JSValue
  | Focus String

-- | Parse
instance Action FormAction where
  action (S "accept")       = Accept
  action (S "cancel")       = Cancel
  action (Fn "exec" cmd)    = Exec Interactive $ list str cmd
  action (Fn "sexec" cmd)   = Exec Silent $ list str cmd
  action (Un "msg" value)   = FMsg value
  action (Un "focus" (S v)) = Focus v
  action bad                = error $  "Bad Action" ++ encode bad

-- * Key Matching *************************************************************

type KeyMatch m = Key -> Maybe m

-- | Matches exactly the given key.
exactly :: Key -> m -> KeyMatch m
exactly given msg received | given == received = Just msg
exactly _     _   _                            = Nothing

-- | Matches any Char key
anyChar :: Action m => String -> JSValue -> KeyMatch m
anyChar var arg (KeyChar c) = Just $ action $ subst var [c] arg
anyChar _   _   _           = Nothing

-- | Matches any Ctrl key
anyCtrl :: Action m => String -> JSValue -> KeyMatch m
anyCtrl var arg (KeyCtrl c) = Just $ action $ subst var [c] arg
anyCtrl _   _   _           = Nothing

-- | Replace strings matching `name` with `val`.
subst :: String -> String -> JSValue -> JSValue
subst name val orig = go orig
  where
    go (S s) | s == name = JSString (toJSString val)
    go (A items)         = JSArray $ go <$> items
    go (JSObject _)      = error $ "Not Implemented"
    go x                 = x

keyMatch :: Action m => JSValue -> KeyMatch m
keyMatch (A [Un "Char" (S v@('$' : _ : _)), a]) = anyChar v a
keyMatch (A [Un "Ctrl" (S v@('$' : _ : _)), a]) = anyCtrl v a
keyMatch (A [Un "Char" (S [c]), a]) = exactly (KeyChar c)  $ action a
keyMatch (A [Un "Ctrl" (S [c]), a]) = exactly (KeyCtrl c)  $ action a
keyMatch (A [S "Enter",     a])     = exactly KeyEnter     $ action a
keyMatch (A [S "Backspace", a])     = exactly KeyBackspace $ action a
keyMatch (A [S "Tab",       a])     = exactly KeyTab       $ action a
keyMatch (A [S "BackTab",   a])     = exactly KeyBackTab   $ action a
keyMatch (A [S "Escape",    a])     = exactly KeyEscape    $ action a
keyMatch (A [S "Delete",    a])     = exactly KeyDelete    $ action a
keyMatch (A [S "Up",        a])     = exactly KeyUp        $ action a
keyMatch (A [S "Down",      a])     = exactly KeyDown      $ action a
keyMatch (A [S "Left",      a])     = exactly KeyLeft      $ action a
keyMatch (A [S "Right",     a])     = exactly KeyRight     $ action a
keyMatch (A [S "PageUp",    a])     = exactly KeyPageUp    $ action a
keyMatch (A [S "PageDown",  a])     = exactly KeyPageDown  $ action a
keyMatch (A [S "Home",      a])     = exactly KeyHome      $ action a
keyMatch (A [S "End",       a])     = exactly KeyEnd       $ action a
keyMatch bad                        = error $ "Invalid Key: " ++ encode bad

-- * Content ******************************************************************

treeval :: JSValue -> Tree
treeval (Fn "leaf"   [S name])          = leaf name
treeval (Fn "branch" (S name : forest)) = branch name $ treeval <$> forest
treeval bad                   = error $ "Not a Tree" ++ encode bad

colorEval :: JSValue -> Color
colorEval (S  "Default")              = ColorDefault
colorEval (S  "Red")                  = ColorRed
colorEval (S  "Green")                = ColorGreen
colorEval (S  "Yellow")               = ColorYellow
colorEval (S  "Blue")                 = ColorBlue
colorEval (S  "Magenta")              = ColorMagenta
colorEval (S  "Cyan")                 = ColorCyan
colorEval (S  "White")                = ColorWhite
colorEval (S  "BrightBlack")          = ColorBrightBlack
colorEval (S  "BrightRed")            = ColorBrightRed
colorEval (S  "BrightGreen")          = ColorBrightGreen
colorEval (S  "BrightYellow")         = ColorBrightYellow
colorEval (S  "BrightBlue")           = ColorBrightBlue
colorEval (S  "BrightMagenta")        = ColorBrightMagenta
colorEval (S  "BrightCyan")           = ColorBrightCyan
colorEval (S  "BrightWhite")          = ColorBrightWhite
colorEval (Un "Full" (I n))           = ColorFull n
colorEval (Fn "True" [I r, I g, I b]) = ColorTrue r g b
colorEval bad                         = error $ "Invalid Color: " ++ encode bad

borderEval :: JSValue -> Border
borderEval (S  "Normal")         = BorderNormal
borderEval (S  "Double")         = BorderDouble
borderEval (S  "Thick")          = BorderThick
borderEval (S  "Round")          = BorderRound
borderEval (S  "Ascii")          = BorderAscii
borderEval (S  "Block")          = BorderBlock
borderEval (S  "Dashed")         = BorderDashed
borderEval (S  "Dotted")         = BorderDotted
borderEval (S  "InnerHalfBlock") = BorderInnerHalfBlock
borderEval (S  "OuterHalfBlock") = BorderInnerHalfBlock
borderEval (S  "Markdown")       = BorderMarkdown
borderEval (S  "None")           = BorderNone
borderEval (Fn "Custom" [(S c), (S h), (S v)])
                                 = BorderCustom (T.pack c) (T.pack h) (T.pack v)
borderEval bad                   = error $ "Invalid Border: " ++ encode bad

spinnerEval :: String -> SpinnerStyle
spinnerEval "Dots"   = SpinnerDots
spinnerEval "Line"   = SpinnerLine
spinnerEval "Clock"  = SpinnerClock
spinnerEval "Bounce" = SpinnerBounce
spinnerEval "Earth"  = SpinnerEarth
spinnerEval "Moon"   = SpinnerMoon
spinnerEval "Grow"   = SpinnerGrow
spinnerEval "Arrow"  = SpinnerArrow
spinnerEval bad      = error $ "Invalid Spinner: " ++ encode bad

sliceEval :: JSValue -> Slice
sliceEval (A [F v, S l, color]) = Slice v l (colorEval color)
sliceEval bad = error $ "Invalid Slice: " ++ encode bad

barEval :: JSValue -> BarItem
barEval (A [F v, S l, color]) = BarItem v l (colorEval color)
barEval bad = error $ "Invalid Bar: " ++ encode bad

barGroupEval :: JSValue -> StackedBarGroup
barGroupEval (A [A items, S label]) = StackedBarGroup (barEval <$> items) label
barGroupEval bad = error $ "Invalid BarGroup: " ++ encode bad

seriesEval :: JSValue -> Series
seriesEval (A [A data', S label, color]) = Series
  (pair float float <$> data')
  label
  (colorEval color)
seriesEval bad = error $ "Invalid Series: " ++ encode bad

heatmapEval :: [JSValue] -> HeatmapData
heatmapEval [A data', A rl, A cl] = HeatmapData
  (grid float data')
  (list str rl)
  (list str cl)
heatmapEval bad = error $ "Invalid Heatmap: " ++ encode bad

-- | Evaluate JSON to a View.
--
-- I could call it `render`, but this would collide with
-- Layoutz.Render.
eval :: Action m => JSValue -> View m
eval (Un "text" (S val))           = text val
eval (Fn "br" [])                  = br
eval (Fn "vstack" elts)            = vstack    $ eval <$> elts
eval (Fn "row" elts)               = vstack    $ eval <$> elts
eval (Fn "box" (S t : elts))       = box t     $ eval <$> elts
eval (Fn "banner" elts)            = banner    $ eval <$> elts
eval (Bn "statusCard" (S l) (S c)) = statusCard l c
eval (Fn "ul" elts)                = ul        $ eval <$> elts
eval (Fn "ol" elts)                = ol        $ eval <$> elts
eval (Fn "table" (A h : rows))     = table (list str h) (grid eval rows)
eval (Fn "section" (S title : es)) = section title $ eval <$> es
eval (Fn "kv" pairs)               = kv $ pair str str <$> pairs
eval (Fn "tree" ((S name) : frst)) = tree name $ treeval <$> frst
eval (Fn "hr" [])                  = hr
eval (Fn "vr" [])                  = vr
eval (Bn "inlineBar" (S l) (F p))  = inlineBar l p
eval (Fn "chart" data')            = chart $ pair str float <$> data'

-- ** Attributes

eval (Bn "fg" color view) = fg (colorEval color) $ eval view

eval (Un "styleBold"          view) = styleBold           $ eval view
eval (Un "styleDim"           view) = styleDim            $ eval view
eval (Un "styleItalic"        view) = styleItalic         $ eval view
eval (Un "styleUnderline"     view) = styleUnderline      $ eval view
eval (Un "styleBlink"         view) = styleBlink          $ eval view
eval (Un "styleReverse"       view) = styleReverse        $ eval view
eval (Un "styleHiden"         view) = styleHidden         $ eval view
eval (Un "styleStrikethrough" view) = styleStrikethrough  $ eval view

eval (Bn "border" b view) = border (borderEval b) $ eval view

eval (Bn "gap"    (I n) view)   = gap n     $ eval view
eval (Bn "glyph"  (S g) view)   = glyph g   $ eval view
eval (Bn "size"   (I n) view)   = size n    $ eval view
eval (Bn "accent" color view)   = accent (colorEval color) $ eval view
eval (Bn "ellipsis" (S s) view) = ellipsis s $ eval view

eval (Un "underline" view) = underline      $ eval view
eval (Un "center"    view) = Layoutz.center $ eval view

eval (Bn "centerIn" (I n) view) = centerIn n $ eval view
eval (Bn "pad"      (I n) view) = pad n    $ eval view
eval (Bn "margin"   (S s) view) = margin s $ eval view
eval (Bn "clip"     (I n) view) = clip n   $ eval view
eval (Un "fill" view) = fill $ eval view

-- overlay
eval (Bn "overlay"     b     t)    = overlay (eval b) $ eval t
eval (Bn "fixedWidth"  (I w) view) = fixedWidth  w $ eval view
eval (Bn "fixedHeight" (I h) view) = fixedHeight h $ eval view
eval (Bn "alignLeft"   (I w) view) = alignLeft   w $ eval view
eval (Bn "alignRight"  (I w) view) = alignRight  w $ eval view
eval (Bn "alignCenter" (I w) view) = alignCenter w $ eval view
eval (Bn "justify"     (I w) view) = alignCenter w $ eval view
eval (Bn "wrap"        (I w) view) = wrap        w $ eval view

-- ** Events

-- onClick
-- onScroll

eval (Fn "onKey" [A keys, view]) = onKey (mapKeys keys) $ eval view
  where
    mapKeys :: Action m => [JSValue] -> KeyMatch m
    mapKeys rawkeys key = foldl' (<|>) Nothing $ ((flip keyMatch) key) <$> rawkeys

-- button
-- focusable
-- focusStyle
-- clickAt
-- scrollAt
-- pressKey
-- focusOrder

-- ** Widgets

-- viewport
-- viewportTop
-- viewportBottom
-- SelectList
-- selectList
-- selectListOf
-- selectedItem

-- ** Spinners

eval (Fn "spinner" [S l, I f, S s]) = spinner l f (spinnerEval s)

-- ** Plots

eval (Fn "plotSparkline" data') = plotSparkline $ float <$> data'

eval (Un "sized" sizedView) = sized $ helper' sizedView
  where
    helper' :: JSValue -> Int -> Int -> View m
    helper' (Fn "plotLine"     data') = plotLine       <--> (seriesEval <$> data')
    helper' (Fn "plotPie"      data') = plotPie        <--> (sliceEval <$> data')
    helper' (Fn "plotBar"      data') = plotBar        <--> (barEval   <$> data')
    helper' (Fn "plotStackedBar"  d') = plotStackedBar <--> (barGroupEval <$> d')
    helper' (Un "kittyImage"  (A d')) = kittyImage (list int d')
    helper' (Fn "kittyRGB" [A d', I pw, I ph]) = kittyRGB (list int d') pw ph
    helper' (Fn "kittyRGBA" [A d', I pw, I ph]) = kittyRGBA (list int d') pw ph
    helper' bad = error $ "Not a sized view: " ++ encode bad

eval (Fn "plotLine"       ((I w): (I h): data')) = plotLine        w h $ seriesEval   <$> data'
eval (Fn "plotPie"        ((I w): (I h): data')) = plotPie         w h $ sliceEval    <$> data'
eval (Fn "plotBar"        ((I w): (I h): data')) = plotBar         w h $ barEval      <$> data'
eval (Fn "plotStackedBar" ((I w): (I h): data')) = plotStackedBar  w h $ barGroupEval <$> data'

eval (Fn "plotHeatmap" data') = plotHeatmap $ heatmapEval $ data'
eval (Fn "plotHeatmap'" (I cw : data')) = plotHeatmap' cw $ heatmapEval $ data'

-- ** Kitty graphics

eval (Fn "kittyImage" [A data', I c, I r]) = kittyImage (list int data') c r
eval (Fn "kittyRGB" [A data', I w, I h, I c, I r])   = kittyRGB (list int data') w h c r
eval (Fn "kittyRGBA" [A data', I w, I h, I c, I r])  = kittyRGBA (list int data') w h c r

-- XXX: kittyImageFile requires IO

-- ** XXX keep this case last!
eval bad = banner [text "Not Implemented", text $ encode bad] & fg ColorRed

-- | Decode json from text.
decodeFrame :: Action m => String -> View m
decodeFrame encoded = case decode encoded of
  Ok frame -> eval frame
  Error err -> banner
    [ text "Json Decode Error"
    , text err
    , text encoded
    ]

-- * Dashboard Mode ***********************************************************

-- | Holds app global options.
data Opts = Opts
  { hIn :: Handle
  , hOut :: Handle
  , debug :: Bool
  }

-- | Display frames as they come in, don't respond events
dashboard :: Opts -> LayoutzApp String String
dashboard options = LayoutzApp
  { appInit   = ("[\"text\", \"Initial Frame\"]", readFrame)
  , appUpdate = update
  , appSubscriptions = const subNone
  , appView = decodeFrame
  }
  where
    update ""    _ = ("", cmdQuit)
    update frame _ = (frame, readFrame)

    readFrame = cmdTask $ do
      result :: Either IOError String <- try $ hGetLine options.hIn
      return $ fromRight "" result

-- * App Mode *****************************************************************

data AppAction
  = Frame String
  | Quit
  | Die String
  | AKey Key
  | AMsg JSValue
  | Log String

instance Action AppAction where
  action (S  "quit")        = Quit
  action (Un "die" (S msg)) = Die msg
  action (Un "msg" value)   = AMsg value
  action (Un "log" (S msg)) = Log msg
  action bad = error $ "Invalid Action: " ++ encode bad

data AppState = AppState
  { frame   :: View AppAction
  , lastMsg :: JSValue
  , lastKey :: Maybe Key
  , logs    :: [String]
  }

ainit :: AppState
ainit = AppState
  { frame   = text "Initial Frame"
  , lastMsg = JSNull
  , lastKey = Nothing
  , logs    = []
  }

aRender :: Bool -> AppState -> View AppAction
aRender False state = state.frame
aRender True state = row [
  box "App State" [state.frame],
    vstack [
      text $ encode $ state.lastMsg,
        display $ state.lastKey,
        vstack $ text <$> state.logs
      ]
  ]

app :: Opts -> LayoutzApp AppState AppAction
app options = LayoutzApp {
  appInit   = (ainit, cmdTask readFrame),
  appUpdate = aUpdate,
  appSubscriptions = const $ subKeyPress $ Just . AKey,
  appView = aRender options.debug
} where
    aUpdate :: AppAction -> AppState -> (AppState, Cmd AppAction)
    aUpdate (Frame "")    st = (st, cmdQuit)
    aUpdate (Frame frame) st = (st {frame = decodeFrame frame}, cmdNone)
    aUpdate Quit          st = (st, cmdQuit)
    aUpdate (Die e)       st = (st, cmdFire $ die e)
    aUpdate (AMsg ms)     st = (st {lastMsg = ms}, cmdWrite options.hOut $ encode ms)
    aUpdate (AKey k)      st = (st {lastKey = Just k}, cmdNone)
    aUpdate (Log k)       st = (st {logs = k : st.logs}, cmdNone)

    cmdWrite h s = cmdTask $ do
      hPutStrLn h s
      hFlush h
      readFrame

    readFrame = do
      result :: Either IOError String <- try $ hGetLine options.hIn
      case result of
        Left  err   -> return $ Log $ show err
        Right frame -> return $ Frame frame

-- * Form Mode ****************************************************************

-- TBD

-- ** Terminal input

-- MouseEvent(..)

-- ** Apps

-- Options(..)
-- defaultOptions
-- AppAlignment(..)
-- Key(..)

-- ** Progress loaders ********************************************************

-- LoaderStyle(..)
-- loaderBlocks
-- loaderBar
-- loaderAscii
-- loaderDots
-- loaderLine
-- loaderPipes
-- loaderStyles
-- loader
-- loaderStyled
-- loaderStream
-- loaderStreamStyled

-- * Prompts ******************************************************************

-- askInput
-- askConfirm
-- askChoose
-- askChooseMany
-- askSpin
-- askWrite
-- askFilter
-- askFile
-- askPager

-- * Mainloop *****************************************************************

withCtty :: IO Opts
withCtty = do
  -- get file descriptor to controlling terminal
  tty <- openFd "/dev/tty" ReadWrite defaultFileFlags

  -- preserve original stdin / stdout
  hIn  <- (dup $ fromInteger 0) >>= fdToHandle
  hOut <- (dup $ fromInteger 1) >>= fdToHandle

  -- point stdin / out at the ctty file descriptors. this is needed
  -- because Layoutz does not yet offer any control over the file
  -- descriptors used.
  _ <- dupTo tty (fromInteger 0)
  _ <- dupTo tty (fromInteger 1)

  return $ Opts { hIn = hIn, hOut = hOut, debug = False }

withSubprocess :: [String] -> IO Opts
withSubprocess [] = die "No Command to Execute"
withSubprocess (exe : args) = do
  -- get file descriptor to controlling terminal
  tty <- openFd "/dev/tty" ReadWrite defaultFileFlags

  -- point stdin / out at the ctty file descriptors. this is needed
  -- because Layoutz does not yet offer any control over the file
  -- descriptors used.
  _ <- dupTo tty (fromInteger 0)
  _ <- dupTo tty (fromInteger 1)

  -- create pipe for subprocess
  (p_out_read, p_out_write) <- createPipe
  (p_in_read,  p_in_write)  <- createPipe

  -- fork subprocess
  _ <- forkProcess $ setupChild p_in_read p_out_write
  hIn <- fdToHandle p_out_read
  hOut <- fdToHandle p_in_write

  -- return handles to our end of the pipe
  return $ Opts { hIn, hOut, debug = False }

  where
    setupChild :: Fd -> Fd -> IO ()
    setupChild stdin' stdout' = do
      _ <- dupTo stdin' (fromInteger 0)
      _ <- dupTo stdout' (fromInteger 1)
      executeFile exe True args Nothing

pattern OptAlign :: String -> [String] -> [String]
pattern OptAlign alignment rest <- (("-a" ; "--align") : alignment : rest)

pattern OptInline :: [String] -> [String]
pattern OptInline rest <- (("-i" ; "--inline") : rest)

setAlign :: Options -> AppAlignment -> Options
setAlign o a = o {optAlignment = a}

setInline :: Options -> Bool -> Options
setInline o i = o {optInline = i}

-- | Parse general layoutz options.
parseOpts :: Options -> [String] -> (Options, [String])
-- XXX IF you change, this update the readme!
parseOpts o (OptAlign "center" rest) = parseOpts (setAlign  o AppAlignCenter) rest
parseOpts o (OptAlign "left"   rest) = parseOpts (setAlign  o AppAlignLeft)   rest
parseOpts o (OptAlign "right"  rest) = parseOpts (setAlign  o AppAlignRight)  rest
parseOpts o (OptInline         rest) = parseOpts (setInline o True)           rest
parseOpts o rest = (o, rest)

main :: IO ()
main = do
  args <- getArgs
  let globalOpts' = defaultOptions {optQuitKeys = [KeyCtrl 'd']}
  let (globalOpts, cmd) = parseOpts globalOpts' args
  -- XXX IF you change command line arguments, update the readme!
  case cmd of
    ["dashboard"] -> do
      options <- withCtty
      _ <- run globalOpts $ dashboard options
      return ()
    ["oneshot"] -> do
      view <- hGetContents stdin
      putStrLn $ render $ decodeFrame @String view
      return ()
    ("app" : "-d" : subproc) -> do
      options <- withSubprocess subproc
      _ <- run globalOpts $ app $ options {debug = True}
      return ()
    ("app" : subproc) -> do
      options <- withSubprocess subproc
      _ <- run globalOpts $ app options
      return ()
    ["ask", "input",   prompt, placeHolder, initial] -> do
      opts <- withCtty
      ret <- askInput prompt placeHolder initial
      hPutStrLn opts.hOut $ show $ ret
    ["ask", "confirm", q, d, a, n] -> do
      opts <- withCtty
      ret <- askConfirm q (argBool d) a n
      case ret of
        True  -> hPutStrLn opts.hOut a
        False -> hPutStrLn opts.hOut n
      hClose opts.hOut
      where
        argBool "1" = True
        argBool "0" = False
        argBool x | x == a = True
        argBool x | x == n = False
        argBool bad = error $ "Could not interpret default: " ++ bad
    ("ask" : "choose" : ("-m" ; "--many") : ("-l" ; "--limit") : l : prompt : rest) ->
      let pairs = collectPairs rest
      in do
        opts <- withCtty
        ret <- askChooseMany prompt pairs (read l) snd
        case ret of
          Nothing -> exitFailure
          Just vs -> forM_ (fst <$> vs) $ hPutStrLn opts.hOut
        hClose opts.hOut
    ("ask" : "choose" : ("-m" ; "--many") : prompt : rest) ->
      let pairs = collectPairs rest
      in do
        opts <- withCtty
        ret <- askChooseMany prompt pairs 0 snd
        case ret of
          Nothing -> exitFailure
          Just vs -> forM_ (fst <$> vs) $ hPutStrLn opts.hOut
        hClose opts.hOut
    ("ask" : "choose" : prompt : rest) ->
      let pairs = collectPairs rest
      in do
        opts <- withCtty
        ret <- askChoose prompt pairs snd
        case ret of
          Nothing -> exitFailure
          Just v -> hPutStrLn opts.hOut $ fst v
        hClose opts.hOut
    _ -> hPutStrLn stderr $ "Invalid args: " ++ Prelude.show args
