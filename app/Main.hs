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

{-# LANGUAGE PatternSynonyms #-}
{-# LANGUAGE ViewPatterns #-}

module Main (main) where

import GHC.Num(integerToInt)
import Layoutz
import Data.Text
import Text.JSON
import Control.Exception

-- * Pattern DSL to make this all a bit less tedious. *************************

infixl 8 <-->
(<-->) :: (a -> b -> c -> d) -> c -> b -> a -> d
(<-->) f c b a = f a b c

-- | Shorthand for a null value
pattern Null :: JSValue
pattern Null <- JSNull

-- | Shorthand match for an expected floating point number
pattern F :: Double -> JSValue
pattern F x <- JSRational True (fromRational -> x)

-- | Shorthand match for an expected integer
pattern I :: Integral a => a -> JSValue
pattern I x <- JSRational False (fromInteger . round -> x)

-- | Shorthand match for an arbitrary rational
pattern R :: Rational -> JSValue
pattern R x <- JSRational False x

-- | Shorthand match for expected boolean
pattern B :: Bool -> JSValue
pattern B b <- JSBool b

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

-- | try to extract a list of strings from aribtrary JSON
strList :: [JSValue] -> [String]
strList []  = []
strList ((S h) : t) = h : (strList t)
strList err = error $ "Not A List of Strings: " ++ encode err

-- | Try to extract a 2D grid of view from arbitrary JSON.
grid :: [JSValue] -> [[View m]]
grid []          = []
grid (A row : t) = (eval <$> row) : grid t
grid err         = error $ "Not a List of Views"

-- | Try to extract pairs of strings from arbitrary JSON.
strPair :: JSValue -> (String, String)
strPair (A [S x, S y]) = (x, y)

-- | Try to extract labeled values
lvalue :: JSValue -> (String, Double)
lvalue (A [S l, F v]) = (l, v)

-- * Content ******************************************************************

treeval :: JSValue -> Tree
treeval (Fn "leaf"   [S name])          = leaf name
treeval (Fn "branch" (S name : forest)) = branch name $ treeval <$> forest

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
                                 = BorderCustom (pack c) (pack h) (pack v)

-- | Evaluate JSON to a View.
--
-- I could call it `render`, but this would collide with
-- Layoutz.Render.
eval :: JSValue -> View m
eval (Un "text" (S val))           = text val
eval (Fn "br" [])                  = br
eval (Fn "vstack" elts)            = vstack    $ eval <$> elts
eval (Fn "row" elts)               = vstack    $ eval <$> elts
eval (Fn "box" (S t : elts))       = box t     $ eval <$> elts
eval (Fn "banner" elts)            = banner    $ eval <$> elts
eval (Bn "statusCard" (S l) (S c)) = statusCard l c
eval (Fn "ul" elts)                = ul        $ eval <$> elts
eval (Fn "ol" elts)                = ol        $ eval <$> elts
eval (Fn "table" (A h : rows))     = table (strList h) (grid rows)
eval (Fn "section" (S title : es)) = section title $ eval <$> es
eval (Fn "kv" pairs)               = kv $ strPair <$> pairs
eval (Fn "tree" ((S name) : frst)) = tree name $ treeval <$> frst
eval (Fn "hr" [])                  = hr
eval (Fn "vr" [])                  = vr
eval (Bn "inlineBar" (S l) (F p))  = inlineBar l p
eval (Fn "chart" points)           = chart $ lvalue <$> points

-- ** Attributes

-- gap
eval (Un "styleBold"          view) = styleBold           $ eval view
eval (Un "styleDim"           view) = styleDim            $ eval view
eval (Un "styleItalic"        view) = styleItalic         $ eval view
eval (Un "styleUnderline"     view) = styleUnderline      $ eval view
eval (Un "styleBlink"         view) = styleBlink          $ eval view
eval (Un "styleReverse"       view) = styleReverse        $ eval view
eval (Un "styleHiden"         view) = styleHidden         $ eval view
eval (Un "styleStrikethrough" view) = styleStrikethrough  $ eval view
eval (Bn "border" b           view) = border (borderEval b) $ eval view
eval (Bn "gap" (I n) view) = gap n $ eval view
-- glyph
-- size
-- accent
-- ellipsis
-- underline
-- center
-- centerIn
-- pad
-- margin
-- clip
-- fill
-- sized
-- overlay
-- fixedWidth
-- fixedHeight
-- alignLeft
-- alignRight
-- alignCenter
-- justify
-- wrap
-- (&)

-- ** Events

-- onClick
-- onScroll
-- onKey
-- button
-- focusable
-- focusStyle
-- clickAt
-- scrollAt
-- pressKey
-- focusOrder

-- ** Widgets

-- Viewport
-- viewport
-- viewportTop
-- viewportBottom
-- SelectList
-- selectList
-- selectListOf
-- selectedItem

-- ** Spinners

-- spinner
-- SpinnerStyle(..)

-- ** Plots

-- plotSparkline
-- Series(..)
-- plotLine
-- Slice(..)
-- plotPie
-- BarItem(..)
-- plotBar
-- StackedBarGroup(..)
-- plotStackedBar
-- HeatmapData(..)
-- plotHeatmap
-- plotHeatmap'

-- ** Kitty graphics

-- KittyImage(..)
-- kittyImage
-- kittyRGB
-- kittyRGBA
-- kittyImageFile
-- keep last
eval bad = banner [text "Not Implemented", text $ encode bad] & fg ColorRed

-- | Decode json from text.
decodeFrame :: String -> View m
decodeFrame encoded = case decodeStrict encoded of
  Ok frame -> eval frame
  Error err -> banner
    [ text "Json Decode Error"
    , text err
    ]

-- * App Mode *****************************************************************

-- ** Terminal input

-- Input(..)
-- MouseEvent(..)
-- parseInput
-- Cmd
-- cmdNone
-- cmdFire
-- cmdTask
-- cmdAfterMs
-- cmdQuit
-- cmdFocus
-- executeCmd
-- Sub
-- subNone
-- subKeyPress
-- subEveryMs
-- subAnimationFrame
-- subFocus

-- ** Apps

-- LayoutzApp(..)
-- sandbox
-- run
-- runApp
-- runInline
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

-- | In this mode, reads expressions from STDIN and renders each sequentially
main :: IO ()
main = do
  result :: Either IOException String <- try getLine
  case result of
    Left  _ -> return ()
    Right frame -> do
      putStrLn $ render $ decodeFrame frame
      main
