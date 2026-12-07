{-# LANGUAGE PatternSynonyms #-}
{-# LANGUAGE ViewPatterns #-}

module Main (main) where

import Layoutz
import Text.JSON

-- Pattern DSL to make this all a bit less tedious.
pattern Null :: JSValue
pattern Null <- JSNull

pattern F :: Double -> JSValue
pattern F x <- JSRational True (fromRational -> x)

pattern I :: Integer -> JSValue
pattern I x <- JSRational False (round -> x)

pattern R :: Rational -> JSValue
pattern R x <- JSRational False x

pattern B :: Bool -> JSValue
pattern B b <- JSBool b

pattern S :: String -> JSValue
pattern S s <- JSString (fromJSString -> s)

pattern A :: [JSValue] -> JSValue
pattern A a <- JSArray a

pattern Fn :: String -> [JSValue] -> JSValue
pattern Fn fn args <- A (S fn : args)

pattern Un :: String -> JSValue -> JSValue
pattern Un fn arg <- Fn fn [arg]

pattern Bn :: String -> JSValue -> JSValue -> JSValue
pattern Bn fn a1 a2 <- Fn fn [a1, a2]

strList :: [JSValue] -> [String]
strList []  = []
strList ((S h) : t) = h : (strList t)
strList err = error $ "Not A List of Strings: " ++ show err

grid :: [JSValue] -> [[View m]]
grid []          = []
grid (A row : t) = (eval <$> row) : grid t
grid err         = error $ "Not a List of Views"

-- | Evaluate JSON to a View.
--
-- I could call it `render`, but this would collide with
-- Layoutz.Render.
eval :: JSValue -> View m
eval (TextP val)                   = text val
eval (Fn "br" [])                  = br
eval (Fn "vstack" elts)            = vstack    $ eval <$> elts
eval (Fn "row" elts)               = vstack    $ eval <$> elts
eval (Fn "box" (S t : elts))       = box t     $ eval <$> elts
eval (Fn "banner" elts)            = banner    $ eval <$> elts
eval (Bn "statusCard" (S l) (S c)) = statusCard l c
eval (Fn "ul" elts)                = ul        $ eval <$> elts
eval (Fn "ol" elts)                = ol        $ eval <$> elts
eval (Fn "table" (A h : rows))     = table (strList h) (grid rows)

-- | Decode json from text.
--
-- I could call it `render`, but this would collide with
-- Layoutz.Render.
decodeFrame :: String -> View m
decodeFrame encoded = case decodeStrict encoded of
  Ok frame -> eval frame
  Error err -> banner
    [ text "Json Decode Error"
    , text err
    ]

main :: IO ()
main = do
  frame <- getLine
  putStrLn $ render $ decodeFrame frame
