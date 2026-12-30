#import "SovereignFar.h"
#import "SovereignCore.h"
#import "SovereignJournal.h"

static UIColor *sovHex(uint32_t c, double alpha) { return [UIColor colorWithRed:(c >> 16 & 255) / 255.0 green:(c >> 8 & 255) / 255.0 blue:(c & 255) / 255.0 alpha:alpha]; }
static UIColor *sovWhite(double alpha) { return [UIColor colorWithWhite:1 alpha:alpha]; }

#pragma mark - Drawings

// A drawing is a box, and layers from the back to the front. What was measured fills the box: up for what
// is tall, across for what is long. So a part of the box is that part of the thing.
//   f fill   w fill that is thin in the shadow   d detail, a hole in the shadow   s line   e detail line
//   then the color, the width of a line, and a path: M L C Q Z, O x y rx ry (ellipse), R x y w h r (rounded box)
//   @symbol, color, then x y w h: one of the phone's own symbols. Without a place it is all there is
typedef struct { __unsafe_unretained NSString *ident; double w, h; __unsafe_unretained NSString *layers; } SovFarShape;
static const SovFarShape kShapes[] = {
    {@"dollar", 100, 43,
        @"f7FB77E R 0 0 100 43 3|e3F7A48,1.6 R 4 4 92 35 2|d3F7A48 O 50 21.5 12 14|dBFE0BA O 50 19 5.5 7|dBFE0BA M 40 34 C 41 27 59 27 60 34 Z|d3F7A48 O 17 21.5 6 7|d3F7A48 O 83 21.5 6 7"},
    {@"shark", 100, 46,
        @"f8DB9DC M 100 22 C 96 10 80 7 66 9 L 52 0 C 50 -1 48 0 48.5 3 L 48 11 C 34 13 24 17 14 20 L 3 8 C 1 6 -1 8 0 11 L 5 24 L 1 37 C 0 40 3 41 5 39 L 15 28 C 24 31 34 34 44 35 L 38 44 C 37 46 39 47 41 46 L 60 36 C 78 37 97 34 100 22 Z"
         "|dF3F6F8 M 99 25 C 92 23 80 25 66 28 C 48 31 30 30 15 27 C 26 32 46 36.5 62 36 C 80 36 95 33 99 25 Z|d1D2B3A O 84 17 2 2.4|eC46A72,1.6 M 95 28 C 91 30 87 30.5 83 30|e5B8AB4,1.2 M 70 15 C 68 18 68 21 70 24|e5B8AB4,1.2 M 66 15 C 64 18 64 21 66 24"},
    {@"shaq", 46, 100,
        @"s8A5636,5 M 12 21 L 7 36 L 8 50|s8A5636,5 M 32 21 L 38 34 L 37 46|f8A5636 M 12.6 62 L 20.6 62 L 19.4 94 L 13.4 94 Z|f8A5636 M 23.4 62 L 31.4 62 L 30.6 94 L 24.6 94 Z|fF4F7FA R 13.2 84 6.6 11 1|fF4F7FA R 24.2 84 6.6 11 1|f5B2E86 M 13 93 L 20 93 L 20 100 L 8 100 C 8 97 11 96 13 93 Z|f5B2E86 M 24 93 L 31 93 C 33 96 36 97 36 100 L 24 100 Z"
         "|f8A5636 R 19.4 9 5.2 8 1|f8A5636 O 22 6.6 5 6.6|fF5B935 M 12 19 L 18 15.4 C 20 19 24 19 26 15.4 L 32 19 L 31.4 46 L 12.6 46 Z|fF5B935 M 12.4 45 L 31.6 45 L 33.6 68 L 23.6 68 L 22 54 L 20.4 68 L 10.4 68 Z|e5B2E86,1.4 M 12.6 46 L 31.4 46|e5B2E86,1.8 M 17 25 L 20.6 25 L 18.8 28.4 C 21.8 28.6 21.6 33.4 17 32.6|e5B2E86,1.8 M 26.4 33 L 26.4 25 L 22.8 30.4 L 27.8 30.4"
         "|d2A1C10 O 24 6 0.7 0.8|d2A1C10 O 20.4 6 0.7 0.8|e2A1C10,0.8 M 20.6 9 C 21.4 10 23 10 23.8 9|fEF7F2E O 38 53.6 6.6 6.6|e6E3310,0.8 M 31.6 53.6 L 44.4 53.6|e6E3310,0.8 M 38 47.2 L 38 60"},
    {@"hoop", 60, 100,
        @"f8C98A8 R 48 -14 5 114 1|f8C98A8 M 34 -8 L 50 -2 L 50 3 L 34 0 Z|fF4F7FA R 31 -28 5 34 1|eE4572E,1.4 M 33.5 -20 L 33.5 -4|sF26B2A,3.4 M 4 1.7 L 32 1.7|sE8EEF4,1.3 M 6 3 L 11 22 L 25 22 L 30 3|sE8EEF4,1.1 M 12 3 L 22 22|sE8EEF4,1.1 M 24 3 L 14 22|sE8EEF4,1.1 M 8 11 L 28 11|f5E6875 R 38 95 22 5 1"},
    {@"giraffe", 58, 100,
        @"sD9973A,1.8 M 6 50 C 2 56 3 62 3 68|f6B4423 O 3 70 1.6 3|fD08A30 M 13 56 L 12 100 L 16 100 L 19 58 Z|fD08A30 M 33 56 L 36 100 L 40 100 L 39 52 Z"
         "|fEBB04E M 5 52 C 5 44 14 42 22 42 C 30 40 34 28 37 10 C 37 6 41 5 44 6 L 55 11.5 C 57.5 13 56 16.5 53 16 L 44 15.5 C 43 30 42 44 40 52 C 38 60 30 62 20 61 C 10 61 5 58 5 52 Z"
         "|fEBB04E M 6 54 L 6 100 L 10 100 L 14 60 Z|fEBB04E M 28 58 L 29 100 L 33 100 L 36 56 Z|s8A5A2B,1.6 M 40 7 L 39 1|s8A5A2B,1.6 M 43 7 L 43.5 1|f6B4423 O 39 1.4 1.5 1.4|f6B4423 O 43.5 1.4 1.5 1.4"
         "|dA8662A O 12 49 3.4 2.8|dA8662A O 20 47 3 2.4|dA8662A O 28 48 3.2 3|dA8662A O 16 55 3.2 2.6|dA8662A O 25 55 3.6 2.8|dA8662A O 34 52 2.8 3.4|dA8662A O 36 42 2.2 3|dA8662A O 38 34 2 2.8|dA8662A O 39 26 1.8 2.6|dA8662A O 40 19 1.6 2.2|d2A1C10 O 46.5 9.6 1.1 1.2|fEBB04E M 39 8 L 33 7 L 38 11 Z"},
    {@"trex", 100, 50,
        @"f5C8A48 M 0 18 C 12 19 26 17 38 13 C 50 9 58 12 66 8 C 70 2 78 0 88 1.5 C 96 3 100 6 100 9.5 C 100 11.5 99 12.5 97 12.5 L 84 13.5 L 96 15.5 C 95 18.5 88 19.5 82 19 C 77 20 74 24 70 28 C 66 31 60 32 56 31 L 58 36 L 52 41 L 54 47 L 60 48 L 60 50 L 48 50 L 47 41 L 50 36 L 43 31 L 38 38 L 41 47 L 47 48 L 47 50 L 35 50 L 32 38 L 35 27 C 24 25 12 22 0 18 Z"
         "|f5C8A48 M 70 24 L 75 27 L 74 30 L 72.5 30 L 73 28 L 67 27 Z|dF3EDD8 M 84 13.5 L 86 16 L 88 13.3 L 90 15.8 L 92 13 L 94 15.3 L 96 12.6 Z|dF6E27A O 82 6 1.8 1.6|d1B2415 O 82.4 6 0.8 1.1|d446B35 M 30 16 L 34 25 L 36 14.5 Z|d446B35 M 40 13 L 44 23 L 46 11.5 Z|d446B35 M 50 11 L 54 20 L 56 10.6 Z|d446B35 M 20 17.7 L 23 22 L 25 17 Z"},
    {@"bowling", 100, 30,
        @"fD9A766 R 0 16 100 12 1|eB98446,0.8 M 0 20 L 100 20|eB98446,0.8 M 0 24 L 100 24|f2B3A67 O 12 13.5 7.5 7.5|dC9D4F0 O 10 10.5 1.1 1.1|dC9D4F0 O 13.5 9.6 1.1 1.1|dC9D4F0 O 13 13 1.1 1.1"
         "|fFBF7EE M 96 22 C 92.6 16 95 11 95.4 7.5 C 94.4 4 95 1 97.5 1 C 100 1 100.6 4 99.6 7.5 C 100 11 102.4 16 99 22 Z|fFBF7EE M 88.5 24 C 85 18 87.4 12 87.9 8.5 C 86.8 5 87.5 2 90 2 C 92.5 2 93.2 5 92.1 8.5 C 92.6 12 95 18 91.5 24 Z|dD8413A R 87.7 8 4.6 1.6 0.4|dD8413A R 95.3 7 4.4 1.5 0.4"},
    {@"whale", 100, 30,
        @"f8FBEDF M 100 14 C 98 5 86 2 70 3 C 52 3 32 9 14 11.5 L 4 3.5 C 2 2 0 3 0.6 5 L 5 13 L 0 20 C -0.4 22 2 23 4 21.6 L 15 16.5 C 30 21 50 26 72 25.5 C 88 25 99 22 100 14 Z"
         "|dEFF6FB M 99.6 15.6 C 92 15 82 16.5 72 19 C 62 21 50 21.5 42 21 C 52 24.4 62 25.8 72 25.5 C 88 25 98 22 99.6 15.6 Z|e9DB9CE,0.8 M 96 18.6 C 88 18.4 78 20.6 68 22.6|e9DB9CE,0.8 M 93 21.4 C 86 21.6 78 22.8 70 24.2|f6B9DC6 M 66 20 C 60 23 56 28 55 30 C 60 30 68 27 73 21 Z|d12283A O 83 13.6 1 1.1|e6B9DC6,1 M 99.6 14.6 C 94 13.4 90 14 86 15.6"},
    {@"pool", 100, 40,
        @"fDDE6EA R 0 0 100 40 2|f45B7E0 R 0 4 100 32 1|eF4FBFF,0.8 M 0 10.4 L 100 10.4|eF4FBFF,0.8 M 0 16.8 L 100 16.8|eF4FBFF,0.8 M 0 23.2 L 100 23.2|eF4FBFF,0.8 M 0 29.6 L 100 29.6|fF1C49A O 62 20 2.2 2|sF1C49A,1.4 M 48 20 L 60 20|sF1C49A,1.4 M 58 20 L 66 17.6|dFFFFFF O 45 19 2 0.8|dFFFFFF O 42 21 1.6 0.7"},
    {@"jumbo", 100, 32,
        @"fDCE3EB M 2 15 L 0 1 C 0 0 3 0 5 1 L 15 13 Z|fF5F8FB M 1 15 C 12 12.6 40 12 62 12 C 68 8.6 80 8 86 9.4 C 94 11 99.6 15.6 100 18.4 C 99.6 21.6 92 23.4 84 23.6 L 26 23.6 C 14 22.4 6 19 1 15 Z"
         "|d2F6FB5 M 3 16 C 30 17.6 70 17.6 99.6 17.2 L 100 18.6 C 70 19.4 30 19.4 6 18 Z|d25415F R 89 11.6 4.6 2.2 0.8|e25415F,1 M 66 11.6 L 84 11.6|e8A9BAD,1 M 20 15 L 84 15|fB9C5D1 M 62 20 L 30 28 L 26 28 L 44 20 Z|f8D9CAD R 46 23.4 11 4.6 2.2|f8D9CAD R 36 26 9 4 2|fDCE3EB M 14 17 L 2 19.6 L 0 19.4 L 8 15.6 Z"},
    {@"liberty", 44, 100,
        @"fB9A98E M 2 100 L 5 92 L 39 92 L 42 100 Z|fCDBEA3 M 10 92 L 12 56 L 32 56 L 34 92 Z|dA3937A R 17 66 10 14 1|fD8CAB0 R 10 53 24 4 0.6|f7DBFA6 M 15 53 C 15 40 15 32 17 25 L 27 25 C 30 33 31 42 31 53 Z"
         "|f7DBFA6 M 24 28 L 30.6 8 L 33.4 8.8 L 29 31 Z|f7DBFA6 M 17 26 C 13 28 11 32 11.6 36 L 16 38 L 19 30 Z|f8FCDB4 M 8 31 L 13.4 29.6 L 15 38 L 9.6 39.6 Z|f7DBFA6 O 21.6 19.6 3.5 4.2|s7DBFA6,1 M 18 16 L 14 11.6|s7DBFA6,1 M 19.4 15 L 17.4 9|s7DBFA6,1 M 21.6 14.6 L 21.6 8|s7DBFA6,1 M 23.8 15 L 25.8 9|s7DBFA6,1 M 25 16 L 28.4 12.4"
         "|e5E9D86,1 M 19 30 C 18 38 18 46 18.6 53|e5E9D86,1 M 23 29 C 24 38 24 46 23.6 53|e5E9D86,1 M 27 32 C 28 40 28 47 27.8 53|f9A7B3C R 29.4 5.4 5.4 3 0.8|fFFC53D M 32.2 0 C 34.8 2.4 34.6 4.6 32.2 5.6 C 29.6 4.6 29.8 2.4 32.2 0 Z"},
    {@"saturn", 26, 100,
        @"fE8EDF2 M 3 100 L 6 90 L 20 90 L 23 100 Z|fF6F8FA R 6 46 14 48 0.6|fF6F8FA M 7 46 L 9.4 40 L 9.4 26 L 16.6 26 L 16.6 40 L 19 46 Z|fDDE3EA M 9.4 26 L 11 18 L 15 18 L 16.6 26 Z|fC9D1DA M 11 18 L 13 12.4 L 15 18 Z|s9AA5B1,0.9 M 13 13 L 13 0|d20252B R 6 60 7 5 0|d20252B R 13 65 7 5 0|d20252B R 6 82 3.5 8 0|d20252B R 13 82 3.5 8 0|d20252B R 6 46 14 2.4 0|d20252B R 9.4 38 7.2 2 0|dC8423B R 16.4 50 1.8 9 0|f59636E M 8 100 L 9 95 L 12 95 L 13 100 Z|f59636E M 13.4 100 L 14.4 95 L 17.4 95 L 18.4 100 Z"},
    {@"pyramid", 150, 100,
        @"fE3BE7C M 74 0 L 77 0 L 150 100 L 0 100 Z|dC79C58 M 77 0 L 150 100 L 100 100 Z|eC79C58,1 M 56 25 L 83.5 25|eC79C58,1 M 37.5 50 L 88.5 50|eC79C58,1 M 19 75 L 94 75|dF2DDB0 M 74 0 L 77 0 L 83 13 L 65 13 Z"},
    {@"titanic", 100, 34,
        @"fE0A445 M 25 5 L 30.5 4 L 31.5 18 L 26.5 18 Z|fE0A445 M 37 5 L 42.5 4 L 43.5 18 L 38.5 18 Z|fE0A445 M 49 5 L 54.5 4 L 55.5 18 L 50.5 18 Z|fE0A445 M 61 5 L 66.5 4 L 67.5 18 L 62.5 18 Z|d24201E M 25 5 L 30.5 4 L 30.8 7.6 L 25.3 8 Z|d24201E M 37 5 L 42.5 4 L 42.8 7.6 L 37.3 8 Z|d24201E M 49 5 L 54.5 4 L 54.8 7.6 L 49.3 8 Z|d24201E M 61 5 L 66.5 4 L 66.8 7.6 L 61.3 8 Z"
         "|s8E7A5E,0.8 M 14 19 L 13.4 1|s8E7A5E,0.8 M 84 19 L 85 1|sB8B0A2,0.4 M 13.4 1 L 49 0 L 85 1 L 99 19|fF7F4EC R 18 14.6 58 6 0.6|e6D7A88,0.9 M 20 17.6 L 74 17.6|f2A2D34 M 0 18.6 L 12 20 L 88 20 L 100 18 C 98.6 24 97.6 28 97 31 L 5 31 C 2 28 0.6 23 0 18.6 Z|dF7F4EC M 0.4 20.4 L 12 21.6 L 88 21.6 L 99.4 20 L 99.2 21 L 88 22.4 L 12 22.4 L 0.6 21.4 Z|eD9C98C,0.7 M 8 25.4 L 94 25.4|fA8382F M 3.4 29 L 97.6 29 L 97 34 L 8 34 C 6 32.6 4.6 31 3.4 29 Z"},
    {@"eiffel", 50, 100,
        @"fB07A4A M 1 100 C 10 84 17 66 20.6 44 L 23.2 14 L 24.4 7 L 24.4 0 L 25.6 0 L 25.6 7 L 26.8 14 L 29.4 44 C 33 66 40 84 49 100 L 38 100 C 36 90 32 85 25 85 C 18 85 14 90 12 100 Z|f8C5C35 R 9.4 78 31.2 4 0.6|f8C5C35 R 17.6 52 14.8 3.2 0.6|f8C5C35 R 22 13 6 2.4 0.6|d6E4524 M 21.4 56.4 L 28.6 56.4 L 31.6 74 L 18.4 74 Z|d6E4524 M 24 24 L 26 24 L 27.6 48 L 22.4 48 Z|eB07A4A,1 M 19 73 L 29 57|eB07A4A,1 M 31 73 L 21 57|eB07A4A,0.8 M 22.6 47 L 26.4 33|eB07A4A,0.8 M 27.4 47 L 23.6 33"},
    {@"empire", 40, 100,
        @"fC9C2B4 R 1 82 38 18 0.6|fD6CFC1 R 5 70 30 30 0.6|fE0DACD R 9 34 22 66 0.6|fE0DACD R 11.6 27 16.8 10 0.6|fCFC8BA M 14.6 27 L 16.6 20 L 23.4 20 L 25.4 27 Z|fB9C2CC M 17.6 20 L 18.8 13 L 21.2 13 L 22.4 20 Z|sB9C2CC,1.2 M 20 14 L 20 0|e8D8677,1.1 M 13 38 L 13 98|e8D8677,1.1 M 16.5 30 L 16.5 98|e8D8677,1.1 M 20 30 L 20 98|e8D8677,1.1 M 23.5 30 L 23.5 98|e8D8677,1.1 M 27 38 L 27 98|e9B9484,1.1 M 7.4 74 L 7.4 98|e9B9484,1.1 M 32.6 74 L 32.6 98"},
    {@"wtc", 34, 100,
        @"fB5D3EA M 4 100 L 4 92 L 8.6 24 L 25.4 24 L 30 92 L 30 100 Z|d86B1D3 M 17 24 L 30 92 L 30 100 L 4 100 L 4 92 Z|dD9EBF7 M 17 24 L 23 92 L 11 92 Z|d5F87A6 R 4 92 26 8 0|fDDE6EE R 12.4 21.6 9.2 2.6 0.6|sDDE6EE,1.5 M 17 22 L 17 0|sDDE6EE,0.7 M 13.6 21.6 L 17 12|sDDE6EE,0.7 M 20.4 21.6 L 17 12"},
    {@"burj", 40, 100,
        @"fA9BBCB M 1 100 L 1 88 L 5 88 L 5 74 L 9 74 L 9 58 L 12.6 58 L 12.6 42 L 15.6 42 L 15.6 30 L 18 30 L 18 16 L 19.4 10 L 19.8 0 L 20.4 0 L 21 10 L 22 20 L 22 36 L 24.8 36 L 24.8 50 L 28 50 L 28 66 L 32 66 L 32 80 L 36 80 L 36 92 L 39 92 L 39 100 Z|dD7E3ED M 18 30 L 19.4 10 L 20.2 10 L 20.6 100 L 16.6 100 Z|e7A8FA3,0.9 M 12.6 58 L 12.6 100|e7A8FA3,0.9 M 24.8 50 L 24.8 100|e7A8FA3,0.9 M 9 74 L 9 100|e7A8FA3,0.9 M 28 66 L 28 100|e7A8FA3,0.9 M 5 88 L 5 100|e7A8FA3,0.9 M 32 80 L 32 100"},
    {@"washington", 170, 100,
        @"f5E7A66 M 0 100 C 14 82 24 70 38 60 C 48 50 58 24 72 6 C 76 1 80 0 85 0 C 92 0 96 6 102 14 C 112 28 122 44 136 60 C 148 74 158 86 170 100 Z|d48604F M 85 0 C 92 0 96 6 102 14 C 112 28 122 44 136 60 C 148 74 158 86 170 100 L 104 100 C 92 70 96 36 85 0 Z|dF4F8FA M 72 6 C 76 1 80 0 85 0 C 92 0 96 6 102 14 L 97 24 L 91 15 L 85 27 L 79 17 L 70 28 L 63 22 Z|fD8DEE4 R 80 -5 9 5 0.6|sD8DEE4,1.2 M 91 0 L 91 -11|d3E5446 M 20 100 L 27 84 L 34 100 Z|d3E5446 M 36 100 L 42 86 L 48 100 Z|d3E5446 M 128 100 L 135 84 L 142 100 Z"},
    {@"gate", 100, 36,
        @"f3D86A8 R 0 31 100 5 0|fE2553D R 21 1 4.6 32 0.4|fE2553D R 74.4 1 4.6 32 0.4|fB8412D M 0 23 L 100 23 L 100 25.6 L 0 25.6 Z|sE2553D,1.1 M 0 21 C 8 17 16 10 23.3 2 C 34 18 44 21.6 50 21.6 C 56 21.6 66 18 76.7 2 C 84 10 92 17 100 21|sE2553D,0.5 M 8 17 L 8 23|sE2553D,0.5 M 14 12 L 14 23|sE2553D,0.5 M 30 11 L 30 23|sE2553D,0.5 M 36 16.6 L 36 23|sE2553D,0.5 M 42 20 L 42 23|sE2553D,0.5 M 58 20 L 58 23|sE2553D,0.5 M 64 16.6 L 64 23|sE2553D,0.5 M 70 11 L 70 23|sE2553D,0.5 M 86 12 L 86 23|sE2553D,0.5 M 92 17 L 92 23|d8E2F20 R 22 8 2.6 4 0|d8E2F20 R 22 15 2.6 5 0|d8E2F20 R 75.4 8 2.6 4 0|d8E2F20 R 75.4 15 2.6 5 0"},
    {@"fuji", 190, 100,
        @"f9099BE M 0 100 C 40 84 66 44 82 4 C 84 0 88 2 91 1.6 C 95 0 98 2 102 0.6 C 105 0 107 0 108 4 C 124 44 150 84 190 100 Z|d747DA6 M 102 0.6 C 105 0 107 0 108 4 C 124 44 150 84 190 100 L 112 100 C 104 70 108 34 102 0.6 Z|dFDFEFF M 82 4 C 84 0 88 2 91 1.6 C 95 0 98 2 102 0.6 C 105 0 107 0 108 4 L 120 32 L 113 28 L 108 40 L 101 27 L 95 44 L 88 28 L 81 39 L 77 27 L 70 33 Z"},
    {@"everest", 160, 100,
        @"f77859A M 0 100 L 24 66 L 34 72 L 52 38 L 60 44 L 80 0 L 96 24 L 104 20 L 124 56 L 132 52 L 160 100 Z|d5C6A80 M 80 0 L 96 24 L 104 20 L 124 56 L 132 52 L 160 100 L 86 100 L 94 62 L 82 40 Z|dFBFDFF M 80 0 L 96 24 L 98 34 L 90 28 L 86 42 L 79 26 L 72 40 L 68 27 Z|dFBFDFF M 52 38 L 59 43.6 L 56 54 L 50 48 L 45 58 L 43.6 54 Z|dFBFDFF M 104 20 L 115 40 L 108 36 L 104 44 L 100 31 Z|sE2553D,1.6 M 80 0 L 80 -12|fE2553D M 80 -12 L 90 -9 L 80 -6 Z"},
    {@"mariana", 110, 100,
        @"w5FB4DC R 0 0 110 16 0|w3B8DC0 R 0 16 110 20 0|w25619A R 0 36 110 24 0|w153E70 R 0 60 110 20 0|w0A2247 R 0 80 110 20 0|f6E5A47 M 0 34 C 14 36 26 40 34 54 C 42 70 48 88 53 99 L 57 99 C 61 84 66 66 76 52 C 86 40 98 36 110 33 L 110 100 L 0 100 Z|eF2FBFF,1.4 M 4 5 C 8 2 12 2 16 5 C 20 8 24 8 28 5|dFFD25E O 55 78 3.4 2.2|dFFF3B8 O 58.4 79 1 0.9|dEAF6FF O 36 26 2.4 1.2|dEAF6FF M 33.8 26 L 31 24.4 L 31 27.6 Z"},
    {@"half", 60, 60, @"@shoe.fill,F28C5B"},
    {@"marathon", 60, 60, @"@figure.run,F7C948"},
    {@"tunnel", 60, 60, @"@tram.fill.tunnel,E9D27A"},
    {@"space", 100, 70,
        @"f1B4F94 M 0 70 L 0 58 C 28 44 72 44 100 58 L 100 70 Z|s7FD3FF,2.4 M 0 57 C 28 43 72 43 100 57|s3E8FD0,1.6 M 0 53.6 C 28 39.6 72 39.6 100 53.6|fFFFFFF O 18 20 1.4 1.4|fFFFFFF O 78 12 1.8 1.8|fFFFFFF O 60 30 1 1|fFFFFFF O 90 32 1.2 1.2|fFFFFFF O 36 8 1.1 1.1|fF4F7FA M 48 6 C 53 11 54 20 53 28 L 43 28 C 42 20 43 11 48 6 Z|fE2553D M 43 21 L 38.6 30 L 43.4 28 Z|fE2553D M 53 21 L 57.4 30 L 52.6 28 Z|d2F6FB5 O 48 17 2.3 2.3|fFFC53D M 45 29 L 51 29 L 48 39 Z"},
    {@"earth", 100, 100,
        @"f3C86C8 O 50 50 42 42|@globe.americas.fill,6DB56B -10.35 -10.35 120.7 120.7|sFFC53D,3.4 M 50 -2 L 50 94|fFFC53D M 42 91 L 58 91 L 50 103 Z"},
    {@"wall", 100, 40,
        @"f7FA06A M 0 40 L 0 30 C 16 14 30 22 44 24 C 62 26 76 6 100 10 L 100 40 Z|fD9BE8E M 0 30 C 16 14 30 22 44 24 C 62 26 76 6 100 10 L 100 4 C 76 0 62 19 44 17 C 30 15 16 7 0 23 Z|sD9BE8E,3,3 M 0 21.6 C 16 5.6 30 13.6 44 15.6 C 62 17.6 76 -1.4 100 2.6|fC7A874 R 40 8 11 17 0.6|fC7A874 R 38.8 6 13.4 3.4 0.4|fC7A874 R 82 -5 11 17 0.6|fC7A874 R 80.8 -7 13.4 3.4 0.4|d7A6038 R 44 13 3 5 1|d7A6038 R 86 0 3 5 1"},
    {@"satellite", 100, 56,
        @"f3D74C4 R 0 16 30 22 1|f3D74C4 R 70 16 30 22 1|eBCD4F5,0.9 M 10 16 L 10 38|eBCD4F5,0.9 M 20 16 L 20 38|eBCD4F5,0.9 M 0 27 L 30 27|eBCD4F5,0.9 M 80 16 L 80 38|eBCD4F5,0.9 M 90 16 L 90 38|eBCD4F5,0.9 M 70 27 L 100 27|sC9D1DA,2 M 30 27 L 70 27|fE8C66A R 39 13 22 28 2|dB8923C R 43 18 14 8 1|fF2F5F8 M 38 43 C 42 53 58 53 62 43 Z|sF2F5F8,1.4 M 50 48 L 50 56"},
    {@"world", 100, 100,
        @"f3C86C8 O 50 50 46 46|@globe.americas.fill,6DB56B -16 -16 132 132"},
    {@"moon", 100, 100,
        @"fE9E6DC O 50 50 48 48|dCFCABB O 34 32 12 11|dCFCABB O 62 26 7 6.4|dCFCABB O 66 58 14 13|dCFCABB O 30 66 8 7.4|dCFCABB O 46 82 5 4.4|dCFCABB O 82 38 4.6 4.6|dDAD5C8 O 50 48 5 4.6|dDAD5C8 O 18 46 3.6 4"},
    {@"home", 110, 70,
        @"f3C86C8 O 18 50 17 17|@globe.americas.fill,6DB56B -6.4 25.6 48.8 48.8|fE9E6DC O 98 20 11 11|dCFCABB O 95 16 3 2.8|dCFCABB O 101 24 3.4 3|sFFC53D,2.4,4 M 22 28 C 38 4 66 0 84 12|sFFC53D,2.4,4 M 92 35 C 82 56 58 64 40 56|fFFC53D M 81 5 L 90 15.6 L 77 15.4 Z|fFFC53D M 44 49.6 L 34 53 L 42 61.4 Z"},
};

static const SovFarShape *sovShape(NSString *ident) {
    for (int i = 0; i < sizeof kShapes / sizeof *kShapes; i++) if ([kShapes[i].ident isEqual:ident]) return kShapes + i;
    return NULL;
}

static UIBezierPath *sovPath(NSString *text) {
    UIBezierPath *p = [UIBezierPath bezierPath];
    NSScanner *s = [NSScanner scannerWithString:text];
    double v[6];
    while (!s.atEnd) {
        unichar c = [[s string] characterAtIndex:s.scanLocation];
        if (c == ' ') { s.scanLocation++; continue; }
        s.scanLocation++;
        int need = c == 'M' || c == 'L' ? 2 : c == 'Q' || c == 'O' ? 4 : c == 'R' ? 5 : c == 'C' ? 6 : 0;
        for (int i = 0; i < need; i++) if (![s scanDouble:v + i]) return p;
        if (c == 'M') [p moveToPoint:CGPointMake(v[0], v[1])];
        else if (c == 'L') [p addLineToPoint:CGPointMake(v[0], v[1])];
        else if (c == 'Q') [p addQuadCurveToPoint:CGPointMake(v[2], v[3]) controlPoint:CGPointMake(v[0], v[1])];
        else if (c == 'C') [p addCurveToPoint:CGPointMake(v[4], v[5]) controlPoint1:CGPointMake(v[0], v[1]) controlPoint2:CGPointMake(v[2], v[3])];
        else if (c == 'O') [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(v[0] - v[2], v[1] - v[3], 2 * v[2], 2 * v[3])]];
        else if (c == 'R') [p appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(v[0], v[1], v[2], v[3]) cornerRadius:v[4]]];
        else if (c == 'Z') [p closePath];
    }
    return p;
}

static void sovSymbol(NSString *text, CGRect box, UIColor *shadow, CGBlendMode mode) {
    NSArray<NSString *> *part = [[text substringFromIndex:1] componentsSeparatedByString:@","];
    UIColor *color = shadow ?: sovHex((uint32_t)strtoul(part[1].UTF8String, NULL, 16), 1);
    UIImage *i = [[UIImage systemImageNamed:part[0] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:MAX(box.size.height, 4) weight:UIImageSymbolWeightSemibold]] imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    if (i.size.width <= 0) return;
    double k = MIN(box.size.width / i.size.width, box.size.height / i.size.height);
    CGSize s = CGSizeMake(i.size.width * k, i.size.height * k);
    [i drawInRect:CGRectMake(CGRectGetMidX(box) - s.width / 2, CGRectGetMidY(box) - s.height / 2, s.width, s.height) blendMode:mode alpha:1];
}

// One of them, in a box of its own shape. shadow: only what it covers, in that color.
static void sovOne(NSString *ident, CGRect box, UIColor *shadow) {
    const SovFarShape *shape = sovShape(ident);
    if (!shape) return;
    static NSCache<NSString *, NSArray *> *made;
    made = made ?: [NSCache new];
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSaveGState(c);
    if ([shape->layers hasPrefix:@"@"]) {
        sovSymbol(shape->layers, box, shadow, kCGBlendModeNormal);
        CGContextRestoreGState(c);
        return;
    }
    NSArray *layers = [made objectForKey:ident];
    if (!layers) {
        NSMutableArray *list = [NSMutableArray array];
        for (NSString *l in [shape->layers componentsSeparatedByString:@"|"]) {
            NSUInteger space = [l rangeOfString:@" "].location;
            if ([l hasPrefix:@"@"]) {
                NSArray<NSString *> *at = [[l substringFromIndex:space + 1] componentsSeparatedByString:@" "];
                [list addObject:@[@'@', [l substringToIndex:space], [NSValue valueWithCGRect:CGRectMake(at[0].doubleValue, at[1].doubleValue, at[2].doubleValue, at[3].doubleValue)]]];
                continue;
            }
            NSArray<NSString *> *how = [[l substringWithRange:NSMakeRange(1, space - 1)] componentsSeparatedByString:@","];
            UIBezierPath *p = sovPath([l substringFromIndex:space]);
            p.lineCapStyle = how.count > 2 ? kCGLineCapButt : kCGLineCapRound; p.lineJoinStyle = kCGLineJoinRound;
            if (how.count > 1) p.lineWidth = how[1].doubleValue;
            if (how.count > 2) { CGFloat dash[] = {how[2].doubleValue, how[2].doubleValue}; [p setLineDash:dash count:2 phase:0]; }
            [list addObject:@[@([l characterAtIndex:0]), sovHex((uint32_t)strtoul(how[0].UTF8String, NULL, 16), 1), p]];
        }
        [made setObject:layers = list forKey:ident];
    }
    CGContextTranslateCTM(c, box.origin.x, box.origin.y);
    CGContextScaleCTM(c, box.size.width / shape->w, box.size.height / shape->h);
    if (shadow) { CGContextSetAlpha(c, CGColorGetAlpha(shadow.CGColor)); CGContextBeginTransparencyLayer(c, NULL); }
    UIColor *solid = [shadow colorWithAlphaComponent:1];
    for (NSArray *l in layers) {
        unichar kind = [l[0] unsignedShortValue];
        if (kind == '@') {                              // the land of a globe, without the ring that Apple draws around it
            CGRect at = [l[2] CGRectValue];
            CGContextSaveGState(c);
            CGContextAddEllipseInRect(c, CGRectInset(at, at.size.width * 0.152, at.size.height * 0.152)); CGContextClip(c);
            sovSymbol(l[1], at, shadow ? [solid colorWithAlphaComponent:0.45] : nil, shadow ? kCGBlendModeDestinationOut : kCGBlendModeNormal);
            CGContextRestoreGState(c);
            continue;
        }
        BOOL line = kind == 's' || kind == 'e', detail = kind == 'd' || kind == 'e';
        UIBezierPath *p = l[2];
        if (shadow && detail) CGContextSetBlendMode(c, kCGBlendModeDestinationOut);
        UIColor *color = !shadow ? l[1] : detail ? [solid colorWithAlphaComponent:0.45] : kind == 'w' ? [solid colorWithAlphaComponent:0.4] : solid;
        [color set];
        if (line) [p stroke]; else [p fill];
        CGContextSetBlendMode(c, kCGBlendModeNormal);
    }
    if (shadow) CGContextEndTransparencyLayer(c);
    CGContextRestoreGState(c);
}

static UIColor *sovAmber(void) { return sovHex(0xFFC53D, 1); }

// From one city to the other, the way the map has it: north is up. There, back, and there again.
static void sovRoute(SovFarThing *t, double ratio, CGRect box, UIColor *shadow) {
    double wide = t.to.x - t.from.x;
    if (wide > 180) wide -= 360; else if (wide < -180) wide += 360;
    double x = wide * cos((t.from.y + t.to.y) / 2 * M_PI / 180), y = t.from.y - t.to.y, dot = MIN(MAX(box.size.height * 0.075, 3), 7);
    CGRect in = CGRectInset(box, dot * 2.4, dot * 2.6);
    int legs = MAX(1, (int)MIN(ceil(ratio - 0.004), 10));
    double k = MIN(in.size.width / MAX(fabs(x), 0.0001), in.size.height / MAX(fabs(y) + fabs(x) * 0.16, 0.0001)) * (legs > 2 ? 0.84 : 1);
    CGPoint mid = CGPointMake(CGRectGetMidX(in), CGRectGetMidY(in)), a = CGPointMake(mid.x - x * k / 2, mid.y - y * k / 2), b = CGPointMake(mid.x + x * k / 2, mid.y + y * k / 2);
    double long_ = hypot(b.x - a.x, b.y - a.y);
    CGPoint side = CGPointMake((b.y - a.y) / long_, -(b.x - a.x) / long_);
    if (side.y > 0) side = CGPointMake(-side.x, -side.y);
    double bow = legs < 3 ? 0.28 * long_ : MIN(0.13 * legs * long_, MIN(0.62 * long_, box.size.height * 0.72));      // twice as far as the middle of a way lies from the straight line
    double line = MIN(MAX(box.size.height * (legs > 3 ? 0.032 : 0.045), 1.6), 3.6);
    for (int i = legs - 1; i >= 0; i--) {
        double part = MIN(MAX(ratio - i, 0), 1), lift = bow * (legs == 1 ? 1 : 1 - 2.0 * i / (legs - 1));
        CGPoint from = i % 2 ? b : a, to = i % 2 ? a : b, over = CGPointMake((a.x + b.x) / 2 + side.x * lift, (a.y + b.y) / 2 + side.y * lift);
        UIBezierPath *all = [UIBezierPath bezierPath], *done = [UIBezierPath bezierPath];
        [all moveToPoint:from]; [all addQuadCurveToPoint:to controlPoint:over];
        [done moveToPoint:from];
        for (int j = 1; j <= 48; j++) {
            double s = part * j / 48;
            [done addLineToPoint:CGPointMake((1 - s) * (1 - s) * from.x + 2 * s * (1 - s) * over.x + s * s * to.x, (1 - s) * (1 - s) * from.y + 2 * s * (1 - s) * over.y + s * s * to.y)];
        }
        all.lineWidth = done.lineWidth = line;
        done.lineCapStyle = all.lineCapStyle = kCGLineCapRound; done.lineJoinStyle = kCGLineJoinRound;
        CGFloat dash[] = {0.01, line * 2.2};
        [all setLineDash:dash count:2 phase:0];
        [shadow setStroke]; [all stroke];
        if (part > 0) { [sovAmber() setStroke]; [done stroke]; }
        if (part > 0 && part < 1) { CGPoint at = done.currentPoint; [sovAmber() setFill]; [[UIBezierPath bezierPathWithArcCenter:at radius:line * 1.1 startAngle:0 endAngle:7 clockwise:YES] fill]; }
    }
    void (^mark)(CGPoint, BOOL) = ^(CGPoint at, BOOL there) {
        UIColor *color = there ? sovAmber() : [shadow colorWithAlphaComponent:MIN(CGColorGetAlpha(shadow.CGColor) * 2, 1)];
        UIBezierPath *ring = [UIBezierPath bezierPathWithArcCenter:at radius:dot * 0.8 startAngle:0 endAngle:7 clockwise:YES];
        ring.lineWidth = dot * 0.5;
        [color set]; [ring stroke];
        if (there) [ring fill];
    };
    mark(a, ratio > 0); mark(b, ratio >= 0.985);
}

void SovFarDraw(SovFarThing *t, double ratio, CGRect box, UIColor *shadow) {
    if (!t || box.size.width < 4 || box.size.height < 4 || !(ratio >= 0)) return;
    if (t.kind == SovFarRoute) { sovRoute(t, ratio, box, shadow); return; }
    const SovFarShape *shape = sovShape(t.ident);
    if (!shape) return;
    if (fabs(ratio - round(ratio)) < 0.012 && ratio > 0.5) ratio = round(ratio);
    double w = shape->w, h = shape->h, gap = 0.1;
    BOOL across = t.kind == SovFarLong;
    // Around and there: one of it, and a ring for the way.
    if (t.kind == SovFarGo) {
        double high = MIN(box.size.height, box.size.width * h / w), wide = high * w / h;
        CGRect one = CGRectMake(CGRectGetMidX(box) - wide / 2, CGRectGetMidY(box) - high / 2, wide, high);
        if (ratio == 1 || ratio == 0) { sovOne(t.ident, one, ratio == 1 || [t.ident isEqual:@"moon"] ? nil : shadow); return; }      // the Moon is always there
        int laps = (int)MIN(ceil(ratio), 10);
        double r = MIN(box.size.height, box.size.width) / 2, line = MIN(MIN(MAX(r * 0.085, 2), 5), r * 0.36 / laps);
        double left = laps < ceil(ratio) ? 1 : ratio - (laps - 1), inner = r - laps * line * 1.6;
        CGPoint mid = CGPointMake(CGRectGetMidX(box), CGRectGetMidY(box));
        double k = MIN(inner * 1.3 / w, inner * 1.3 / h);
        sovOne(t.ident, CGRectMake(mid.x - w * k / 2, mid.y - h * k / 2, w * k, h * k), nil);
        for (int i = 0; i < laps; i++) {
            double at = inner + line * (1.6 * i + 0.8), part = i < laps - 1 ? 1 : left;
            UIBezierPath *all = [UIBezierPath bezierPathWithArcCenter:mid radius:at startAngle:-M_PI_2 endAngle:1.5 * M_PI clockwise:YES], *done = [UIBezierPath bezierPathWithArcCenter:mid radius:at startAngle:-M_PI_2 endAngle:-M_PI_2 + 2 * M_PI * part clockwise:YES];
            all.lineWidth = done.lineWidth = line; done.lineCapStyle = kCGLineCapRound;
            [shadow setStroke]; [all stroke];
            [sovAmber() setStroke]; [done stroke];
        }
        return;
    }
    int n = (int)MIN(MAX(ceil(ratio), 1), 1e6);
    if (n > 600) { ratio = 1; n = 1; }                                   // nobody counts them
    // As many in a row as make them largest.
    int columns = n; double size = 0;
    for (int row = 1; row <= n; row++) {
        int col = (n + row - 1) / row;
        double k = MIN(box.size.width / (w * (col + gap * (col - 1))), box.size.height / (h * (row + gap * (row - 1))));
        if (k > size) { size = k; columns = col; }
        if (row > 60) break;
    }
    int rows = (n + columns - 1) / columns;
    double wide = w * size, high = h * size, x0 = CGRectGetMidX(box) - wide * (columns + gap * (columns - 1)) / 2, y0 = CGRectGetMidY(box) - high * (rows + gap * (rows - 1)) / 2;
    CGContextRef c = UIGraphicsGetCurrentContext();
    UIImage *stamp = nil;
    if (n > 24) {
        CGRect one = CGRectMake(0, 0, wide, high);
        stamp = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(ceil(wide), ceil(high))] imageWithActions:^(UIGraphicsImageRendererContext *x) { sovOne(t.ident, one, nil); }];
    }
    for (int i = 0; i < n; i++) {
        CGRect one = CGRectMake(x0 + (i % columns) * wide * (1 + gap), y0 + (i / columns) * high * (1 + gap), wide, high);
        double part = MIN(MAX(ratio - i, 0), 1);
        if (part >= 1) { if (stamp) [stamp drawInRect:CGRectMake(one.origin.x, one.origin.y, stamp.size.width, stamp.size.height)]; else sovOne(t.ident, one, nil); continue; }
        // The rest of it is a shadow. Some things stick out of their box a little.
        CGRect far = CGRectInset(one, -wide, -high), near = far;
        if (across) { near.size.width = CGRectGetMinX(one) + wide * part - near.origin.x; far.origin.x = CGRectGetMaxX(near); }
        else if (t.kind == SovFarDeep) { near.size.height = one.origin.y + high * part - near.origin.y; far.origin.y = CGRectGetMaxY(near); }
        else { far.size.height = one.origin.y + high * (1 - part) - far.origin.y; near.origin.y = CGRectGetMaxY(far); }
        CGContextSaveGState(c); CGContextClipToRect(c, far); sovOne(t.ident, one, shadow); CGContextRestoreGState(c);
        if (part > 0) { CGContextSaveGState(c); CGContextClipToRect(c, near); sovOne(t.ident, one, nil); CGContextRestoreGState(c); }
    }
}

@implementation SovFarPicture {
    SovFarThing *_thing;
    double _ratio;
}
+ (instancetype)of:(SovFarThing *)thing ratio:(double)ratio { SovFarPicture *p = [self new]; [p show:thing ratio:ratio]; return p; }
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.opaque = NO; self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    self.contentMode = UIViewContentModeRedraw;
    self.accessibilityIgnoresInvertColors = YES;
    _shadow = sovWhite(0.3);
    return self;
}
- (void)show:(SovFarThing *)thing ratio:(double)ratio { _thing = thing; _ratio = ratio; [self setNeedsDisplay]; }
- (void)setShadow:(UIColor *)s { _shadow = s; [self setNeedsDisplay]; }
- (void)drawRect:(CGRect)r { SovFarDraw(_thing, _ratio, CGRectInset(self.bounds, 2, 2), _shadow); }
@end

#pragma mark - The sky

typedef struct { double metres; uint32_t day, night; } SovFarAir;
// White words have to stand on all of it.
static const SovFarAir kAir[] = {{0.5, 0x3E7FBF, 0x2A2C5E}, {60, 0x3475B9, 0x1B2352}, {1500, 0x2A67AE, 0x121A42}, {11000, 0x1F529C, 0x0C1334}, {40000, 0x143876, 0x080E28}, {100000, 0x0A1A44, 0x050A1E}, {500000, 0x040A20, 0x030614}, {4e7, 0x02040F, 0x01030B}, {8e8, 0x010208, 0x010208}};
enum { kAirs = sizeof kAir / sizeof *kAir };
static UIColor *sovAir(int i, BOOL night) { return sovHex(night ? kAir[i].night : kAir[i].day, 1); }
static BOOL sovNight(UITraitCollection *t) { return t.userInterfaceStyle == UIUserInterfaceStyleDark; }
static double sovChance(uint32_t *seed) { *seed = *seed * 1664525u + 1013904223u; return (*seed >> 8) / 16777216.0; }      // the same stars every night

static UIImage *sovCloud(void) {
    static UIImage *cloud; static dispatch_once_t once;
    dispatch_once(&once, ^{
        cloud = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(220, 90)] imageWithActions:^(UIGraphicsImageRendererContext *x) {
            CGContextRef c = x.CGContext;
            CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
            CGGradientRef g = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)@[(id)sovWhite(0.55).CGColor, (id)sovWhite(0.26).CGColor, (id)sovWhite(0).CGColor], (CGFloat[]){0, 0.5, 1});
            double puffs[][3] = {{60, 56, 44}, {100, 44, 42}, {142, 50, 44}, {172, 60, 34}, {34, 62, 28}, {112, 62, 50}};
            for (int i = 0; i < 6; i++) {
                CGContextSaveGState(c);
                CGContextTranslateCTM(c, puffs[i][0], puffs[i][1]); CGContextScaleCTM(c, 1, 0.56);
                CGContextDrawRadialGradient(c, g, CGPointZero, 0, CGPointZero, puffs[i][2], 0);
                CGContextRestoreGState(c);
            }
            CGGradientRelease(g); CGColorSpaceRelease(rgb);
        }];
    });
    return cloud;
}

// Houses along a street, w wide, their feet at the height h.
static void sovStreet(double w, double h, BOOL night) {
    uint32_t seed = 23;
    for (int back = 1; back >= 0; back--) {
        double x = -12;
        UIColor *wall = back ? sovHex(night ? 0x222655 : 0x2F69A8, 1) : sovHex(night ? 0x14173A : 0x23518A, 1);
        while (x < w) {
            double wide = 26 + 30 * sovChance(&seed), high = (back ? 62 : 26) + (back ? 56 : 44) * sovChance(&seed), roof = sovChance(&seed);
            CGRect r = CGRectMake(x, h - high, wide, high);
            [wall setFill]; UIRectFill(r);
            if (roof > 0.72) UIRectFill(CGRectMake(x + wide * 0.45, h - high - 12, 2, 12));
            else if (roof < 0.25) UIRectFill(CGRectMake(x + wide * 0.2, h - high - 5, wide * 0.6, 5));
            for (double yy = r.origin.y + 7; yy < h - 10; yy += 11) for (double xx = x + 6; xx < x + wide - 7; xx += 9) {
                double lit = sovChance(&seed);
                if (night ? lit > 0.6 : lit > 0.45) { [(night ? sovHex(lit > 0.9 ? 0xFFE6A8 : 0xF2B65E, back ? 0.5 : 0.85) : sovWhite(back ? 0.10 : 0.16)) setFill]; UIRectFill(CGRectMake(xx, yy, 4, 5.5)); }
            }
            x += wide + (back ? 2 : 5 * sovChance(&seed));
        }
    }
}

static UIFont *sovRound(UIFontTextStyle style, CGFloat size, UIFontWeight weight, CGFloat most) {
    UIFontDescriptor *d = [[UIFont systemFontOfSize:size weight:weight].fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    UIFont *font = [UIFont fontWithDescriptor:d size:size];
    return most > 0 ? [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:font maximumPointSize:most] : font;
}
static UILabel *sovLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *l = [UILabel new];
    l.text = text; l.font = font; l.textColor = color;
    l.adjustsFontForContentSizeCategory = YES;
    l.numberOfLines = 0;
    return l;
}
static UIStackView *sovStack(UILayoutConstraintAxis axis, CGFloat gap, NSArray<UIView *> *views) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis; s.spacing = gap;
    return s;
}
static void sovPin(UIView *v, UIView *to, UIEdgeInsets in) {
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [to addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.topAnchor constraintEqualToAnchor:to.topAnchor constant:in.top], [v.leadingAnchor constraintEqualToAnchor:to.leadingAnchor constant:in.left],
        [v.trailingAnchor constraintEqualToAnchor:to.trailingAnchor constant:-in.right], [v.bottomAnchor constraintEqualToAnchor:to.bottomAnchor constant:-in.bottom]]];
}
static UIFont *sovFont(UIFontTextStyle style) { return [UIFont preferredFontForTextStyle:style]; }
// The number large, its unit small.
static NSAttributedString *sovBig(double metres, UIFont *font) {
    NSString *text = SovFarLength(metres, NO);
    NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:text attributes:@{NSFontAttributeName: [UIFont fontWithDescriptor:[font.fontDescriptor fontDescriptorByAddingAttributes:@{UIFontDescriptorFeatureSettingsAttribute: @[@{UIFontFeatureTypeIdentifierKey: @6, UIFontFeatureSelectorIdentifierKey: @0}]}] size:0]}];
    NSRange r = [text rangeOfCharacterFromSet:NSCharacterSet.decimalDigitCharacterSet options:NSBackwardsSearch];
    if (r.location != NSNotFound && NSMaxRange(r) < text.length) [a addAttribute:NSFontAttributeName value:[UIFont fontWithDescriptor:font.fontDescriptor size:font.pointSize * 0.56] range:NSMakeRange(NSMaxRange(r), text.length - NSMaxRange(r))];
    return a;
}
static NSString *sovCount(NSInteger n) { return [NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle]; }
static NSString *sovVideos(NSInteger n) { return [NSString stringWithFormat:@"%@ %@", sovCount(n), n == 1 ? @"video" : @"videos"]; }

#pragma mark - The card in Stats

@interface SovFarSkyView : UIView @end                 // a piece of it, near the ground
@implementation SovFarSkyView
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithFrame:(CGRect)f { if ((self = [super initWithFrame:f])) [self p_paint]; return self; }
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self p_paint]; }
- (void)p_paint {
    BOOL night = sovNight(self.traitCollection);
    ((CAGradientLayer *)self.layer).colors = @[(id)sovAir(night ? 3 : 2, night).CGColor, (id)sovAir(0, night).CGColor];
}
@end

@implementation SovFarCard
+ (instancetype)cardFor:(NSInteger)videos seconds:(double)seconds tap:(void (^)(void))tap {
    SovFarWay way = SovereignFar.way;
    double metres = way == SovFarThumb ? videos * SovereignFar.page : [SovereignFar film:seconds];
    SovFarSaying *say = [SovereignFar isOn] ? [SovFarSaying about:metres].firstObject : nil;
    if (!say) return nil;
    SovFarCard *card = [self new];
    card.layer.cornerRadius = 12; card.layer.cornerCurve = kCACornerCurveContinuous; card.clipsToBounds = YES;
    UIView *sky = [SovFarSkyView new];
    sky.userInteractionEnabled = NO;
    sovPin(sky, card, UIEdgeInsetsZero);
    UILabel *head = sovLabel(way == SovFarThumb ? @"How far your thumb went" : @"Your videos as 35 mm film", sovFont(UIFontTextStyleSubheadline), sovWhite(0.85)), *big = sovLabel(@"", sovFont(UIFontTextStyleBody), UIColor.whiteColor);
    big.attributedText = sovBig(metres, sovRound(UIFontTextStyleLargeTitle, 40, UIFontWeightBold, 64));
    big.numberOfLines = 1; big.adjustsFontSizeToFitWidth = YES; big.minimumScaleFactor = 0.5;
    UILabel *line = sovLabel(say.text, sovRound(UIFontTextStyleHeadline, 17, UIFontWeightSemibold, 40), UIColor.whiteColor);
    UIStackView *words = sovStack(UILayoutConstraintAxisVertical, 0, @[head, big, line]);
    [words setCustomSpacing:2 afterView:big];
    SovFarPicture *picture = [SovFarPicture of:say.thing ratio:say.ratio];
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(UIScreen.mainScreen.traitCollection.preferredContentSizeCategory);
    UIStackView *all = sovStack(large ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal, large ? 12 : 16, @[words, picture]);
    all.alignment = large ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
    all.userInteractionEnabled = NO;
    [picture.heightAnchor constraintEqualToConstant:100].active = YES;
    if (!large) [picture.widthAnchor constraintEqualToAnchor:all.widthAnchor multiplier:0.44].active = YES;
    sovPin(all, card, UIEdgeInsetsMake(14, 16, 14, 34));
    UIImageView *more = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
    more.tintColor = sovWhite(0.6);
    more.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:more];
    [NSLayoutConstraint activateConstraints:@[[more.centerYAnchor constraintEqualToAnchor:card.centerYAnchor], [more.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14]]];
    [card addAction:[UIAction actionWithHandler:^(UIAction *a) { if (tap) tap(); }] forControlEvents:UIControlEventTouchUpInside];
    card.isAccessibilityElement = YES;
    card.accessibilityTraits = UIAccessibilityTraitButton;
    card.accessibilityLabel = [NSString stringWithFormat:@"%@: %@. %@.", head.text, SovFarLength(metres, YES), say.text];
    card.accessibilityHint = @"Shows how far your thumb went";
    return card;
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; self.alpha = h ? 0.8 : 1; }
@end

#pragma mark - All the way up

@interface SovFarStop : UIView                          // one thing at the side of the way
@property (nonatomic, strong) SovFarThing *thing;
@property (nonatomic, strong) SovFarPicture *picture;
@property (nonatomic, strong) UILabel *name, *size, *when;
@property (nonatomic) BOOL passed;
@end
@implementation SovFarStop
- (void)setPassed:(BOOL)p {
    if (_passed == p) return;
    _passed = p;
    [UIView transitionWithView:self.picture duration:UIAccessibilityIsReduceMotionEnabled() || !self.window ? 0 : 0.25 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{
        [self.picture show:self.thing ratio:p];
        [self.picture.layer displayIfNeeded];
    } completion:nil];
}
@end

static UIImage *sovTile(BOOL film);
static NSString *sovDayName(NSDate *day, NSDate *now);
static const CGFloat kUnder = 168;                      // of the street, under the zero
static const double kDecade = 290;                      // points for ten times as far, unless the things on the way need more

@interface SovFarClock : NSObject { @public __weak SovFarScreen *screen; } @end
@interface SovFarScreen () <UIScrollViewDelegate> - (void)p_frame:(CADisplayLink *)link; @end
@implementation SovFarClock
- (void)tick:(CADisplayLink *)link { if (screen) [screen p_frame:link]; else [link invalidate]; }
@end

@implementation SovFarScreen {
    SovFarStory *_story;
    SovFarWay _way;
    NSArray<SovFarSaying *> *_sayings;
    NSUInteger _pick;
    UIScrollView *_scroll;
    UIView *_sky, *_world, *_trail, *_head, *_panel;    // the sky is behind all of it and moves along
    CAGradientLayer *_fade;                             // names do not run into the buttons at the top
    UIImageView *_mark;
    NSMutableArray<SovFarStop *> *_stops;
    NSMutableArray<NSNumber *> *_up;                    // how high each of them stands, in points over the street
    UILabel *_caption, *_big, *_line, *_next, *_gauge;
    UIView *_gaugeBox;
    UIButton *_turn, *_back;
    SovFarPicture *_picture;
    CGSize _built;
    NSString *_builtFor;
    CADisplayLink *_link;
    CFTimeInterval _began;
    double _from, _to, _at;                             // the thumb, in points over the street
    NSInteger _felt;                                    // the last thing the finger went past
    BOOL _shown, _flown;
}

+ (void)presentFrom:(UIViewController *)from {
    while (from.presentedViewController && !from.presentedViewController.isBeingDismissed) from = from.presentedViewController;
    SovFarScreen *s = [self new];
    __weak UIViewController *weak = s;
    s.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [weak dismissViewControllerAnimated:YES completion:nil]; }]];
    [from presentViewController:sovNav(s) animated:YES completion:nil];
}
- (instancetype)initWithStory:(SovFarStory *)story { if ((self = [super initWithNibName:nil bundle:nil])) _story = story; return self; }
- (void)dealloc { [_link invalidate]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"How far";
    _way = SovereignFar.way;
    _felt = -1;
    self.view.backgroundColor = sovAir(0, sovNight(self.traitCollection));
    UINavigationBarAppearance *clear = [UINavigationBarAppearance new];
    [clear configureWithTransparentBackground];
    clear.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor};
    self.navigationItem.standardAppearance = self.navigationItem.scrollEdgeAppearance = self.navigationItem.compactAppearance = clear;
    __weak SovFarScreen *me = self;
    UISegmentedControl *ways = [[UISegmentedControl alloc] initWithItems:@[@"Thumb", @"Film"]];
    ways.selectedSegmentIndex = _way;
    ways.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [ways addAction:[UIAction actionWithHandler:^(UIAction *a) { [me p_turnTo:((UISegmentedControl *)a.sender).selectedSegmentIndex]; }] forControlEvents:UIControlEventValueChanged];
    self.navigationItem.titleView = ways;
    UIBarButtonItem *share = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.up"] style:UIBarButtonItemStylePlain target:self action:@selector(sharePicture)];
    share.accessibilityLabel = @"Share as a picture";
    share.enabled = NO;
    self.navigationItem.rightBarButtonItem = share;

    _scroll = [UIScrollView new];
    _scroll.delegate = self;
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scroll.scrollsToTop = NO;                          // nobody wants to go to the Moon by accident
    _sky = [UIView new];
    _sky.userInteractionEnabled = NO;
    [self.view addSubview:_sky];
    UIView *front = [UIView new];
    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor];
    front.layer.mask = _fade;
    sovPin(front, self.view, UIEdgeInsetsZero);
    sovPin(_scroll, front, UIEdgeInsetsZero);
    _world = [UIView new];
    [_scroll addSubview:_world];
    [self p_makeGauge];
    [self p_makePanel];
    if (_story) [self p_have:_story];
    else [SovereignFar story:^(SovFarStory *s) { [me p_have:s]; }];
}
- (void)p_have:(SovFarStory *)story {
    _story = story;
    self.navigationItem.rightBarButtonItem.enabled = story.videos > 0;
    _built = CGSizeZero;
    [self.view setNeedsLayout];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    bar.tintColor = UIColor.whiteColor;
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self p_land];
    UINavigationBar *bar = self.navigationController.navigationBar;
    bar.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
    bar.tintColor = nil;
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; _shown = YES; [self p_fly]; }
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

#pragma mark The panel

- (void)p_makePanel {
    UIVisualEffectView *box = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
    _panel = box;
    box.layer.cornerRadius = 26; box.layer.cornerCurve = kCACornerCurveContinuous; box.clipsToBounds = YES;
    box.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityLarge;
    _caption = sovLabel(@" ", sovFont(UIFontTextStyleSubheadline), sovWhite(0.8));
    _big = sovLabel(@" ", sovFont(UIFontTextStyleBody), UIColor.whiteColor);
    _big.numberOfLines = 1; _big.adjustsFontSizeToFitWidth = YES; _big.minimumScaleFactor = 0.5;
    _picture = [SovFarPicture new];
    _line = sovLabel(@" ", sovRound(UIFontTextStyleTitle3, 20, UIFontWeightSemibold, 40), UIColor.whiteColor);
    _next = sovLabel(@" ", sovFont(UIFontTextStyleSubheadline), sovWhite(0.8));
    __weak SovFarScreen *me = self;
    _turn = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"arrow.triangle.2.circlepath" withConfiguration:[UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody]] identifier:nil handler:^(UIAction *a) { [me p_another]; }]];
    _turn.tintColor = sovWhite(0.8);
    _turn.accessibilityLabel = @"Compare it with something else";
    [_turn.widthAnchor constraintEqualToConstant:44].active = YES;
    [_turn.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [_turn setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *numbers = sovStack(UILayoutConstraintAxisVertical, -2, @[_caption, _big]);
    UIStackView *top = sovStack(UILayoutConstraintAxisHorizontal, 12, @[numbers, _picture]), *middle = sovStack(UILayoutConstraintAxisHorizontal, 4, @[_line, _turn]);
    top.alignment = middle.alignment = UIStackViewAlignmentCenter;
    [_picture.widthAnchor constraintEqualToAnchor:top.widthAnchor multiplier:0.44].active = YES;
    [_picture.heightAnchor constraintEqualToConstant:84].active = YES;
    UIStackView *all = sovStack(UILayoutConstraintAxisVertical, 0, @[top, middle, _next]);
    sovPin(all, box.contentView, UIEdgeInsetsMake(12, 20, 16, 14));
    box.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:box];
    NSLayoutConstraint *wide = [box.widthAnchor constraintEqualToAnchor:self.view.widthAnchor constant:-24];
    wide.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[wide, [box.widthAnchor constraintLessThanOrEqualToConstant:520], [box.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [box.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-4]]];
    [box addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(p_another)]];

    UIButtonConfiguration *c = [UIButtonConfiguration filledButtonConfiguration];
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.baseBackgroundColor = UIColor.whiteColor; c.baseForegroundColor = UIColor.blackColor;
    c.imagePadding = 6;
    c.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleFootnote];
    _back = [UIButton buttonWithConfiguration:c primaryAction:[UIAction actionWithHandler:^(UIAction *a) { [me p_goBack]; }]];
    _back.alpha = 0;
    _back.maximumContentSizeCategory = UIContentSizeCategoryAccessibilityMedium;
    _back.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_back];
    [NSLayoutConstraint activateConstraints:@[[_back.leadingAnchor constraintEqualToAnchor:box.leadingAnchor], [_back.bottomAnchor constraintEqualToAnchor:box.topAnchor constant:-12], [_back.heightAnchor constraintGreaterThanOrEqualToConstant:44]]];
}

- (void)p_say {
    double metres = [_story metres:_way];
    _caption.text = _way == SovFarThumb ? [@"Your thumb, " stringByAppendingString:sovVideos(_story.videos)] : @"Your videos on 35 mm film";
    SovFarSaying *s = _sayings.count ? _sayings[_pick % _sayings.count] : nil;
    _line.text = s.text ?: @"Nothing here yet";
    [_picture show:s.thing ratio:s.ratio];
    _turn.hidden = _sayings.count < 2;
    SovFarThing *next = [_story next:_way];
    _next.text = !_story.videos ? @"" : !next ? @"That\u2019s everything. Nothing on this list is farther." : [NSString stringWithFormat:@"Next: %@, %@", next.name, SovFarWhen([_story daysTo:next by:_way], NSDate.date)];
    _big.accessibilityLabel = SovFarLength(metres, YES);
}
- (void)p_another {
    if (_sayings.count < 2 || _link) return;
    _pick = (_pick + 1) % _sayings.count;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [UIView transitionWithView:_panel duration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.25 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{ [self p_say]; } completion:nil];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _line.text);
}
- (void)p_turnTo:(SovFarWay)way {
    if (way == _way) return;
    [self p_land];
    _way = SovereignFar.way = way;
    [self p_dress];
    [self p_flyFrom:_at];
}

- (void)sharePicture {
    if (!_sayings.count) return;
    UIImage *picture = [SovFarScreen pictureOf:_story way:_way saying:_sayings[_pick % _sayings.count]];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[picture] applicationActivities:nil];
    share.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:share animated:YES completion:nil];
}

#pragma mark The scale
// From a dollar bill to the Moon is ten digits. Every ten times as far takes the same room, and where the things
// stand closer than their names are high, the ruler is pulled apart. It says so itself: read its numbers.

- (double)p_upTo:(double)metres {
    NSArray<SovFarThing *> *all = [SovFarThing all];
    if (metres <= all[0].metres) return MAX(metres, 0) / all[0].metres * _up[0].doubleValue;
    for (NSUInteger i = 1; i < all.count; i++) if (metres <= all[i].metres) {
        double k = log(metres / all[i - 1].metres) / log(all[i].metres / all[i - 1].metres);
        return _up[i - 1].doubleValue + k * (_up[i].doubleValue - _up[i - 1].doubleValue);
    }
    return _up.lastObject.doubleValue + MIN(log10(metres / all.lastObject.metres) * kDecade, 120);
}
- (double)p_metresAt:(double)up {
    NSArray<SovFarThing *> *all = [SovFarThing all];
    if (up <= _up[0].doubleValue) return MAX(up, 0) / _up[0].doubleValue * all[0].metres;
    for (NSUInteger i = 1; i < all.count; i++) if (up <= _up[i].doubleValue) {
        double k = (up - _up[i - 1].doubleValue) / (_up[i].doubleValue - _up[i - 1].doubleValue);
        return all[i - 1].metres * pow(all[i].metres / all[i - 1].metres, k);
    }
    return all.lastObject.metres * pow(10, (up - _up.lastObject.doubleValue) / kDecade);
}
- (double)p_y:(double)up { return _world.bounds.size.height - kUnder - up; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize s = self.view.bounds.size;
    double clear = self.view.safeAreaInsets.top;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fade.frame = self.view.bounds;
    _fade.locations = @[@0, @(MAX(clear - 8, 0) / MAX(s.height, 1)), @((clear + 26) / MAX(s.height, 1))];
    [CATransaction commit];
    NSString *how = [NSString stringWithFormat:@"%@ %d", self.traitCollection.preferredContentSizeCategory, sovNight(self.traitCollection)];
    if (s.width > 0 && _story && (s.width != _built.width || ![how isEqual:_builtFor])) { _built = s; _builtFor = how; [self p_build]; }
    UIEdgeInsets in = UIEdgeInsetsMake(0, 0, MAX(s.height - CGRectGetMinY(_panel.frame) - 40, 0), 0);
    if (!UIEdgeInsetsEqualToEdgeInsets(in, _scroll.contentInset)) {
        _scroll.contentInset = in;
        if (_up.count && !_link) [self p_look:_at];
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self.view setNeedsLayout]; }

- (void)p_build {
    [self p_land];
    for (UIView *all in @[_world, _sky]) { for (UIView *v in all.subviews) [v removeFromSuperview]; all.layer.sublayers = nil; }
    double w = _built.width;
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory), night = sovNight(self.traitCollection);
    double way = large ? 34 : 88, left = way + (large ? 26 : 30), pic = large ? 72 : 84;
    self.view.backgroundColor = sovAir(0, night);

    _stops = [NSMutableArray array]; _up = [NSMutableArray array];
    double up = 0, half = 0, before = 0;
    for (SovFarThing *t in [SovFarThing all]) {
        SovFarStop *s = [SovFarStop new];
        s.thing = t;
        s.picture = [SovFarPicture of:t ratio:0];
        s.name = sovLabel(t.name, sovRound(UIFontTextStyleHeadline, 17, UIFontWeightSemibold, 48), UIColor.whiteColor);
        s.size = sovLabel([NSString stringWithFormat:@"%@, %@", SovFarLength(t.metres, NO), t.note], sovFont(UIFontTextStyleFootnote), sovWhite(0.85));
        s.when = sovLabel(@" ", sovFont(UIFontTextStyleFootnote), sovWhite(0.85));
        double side = [t.ident isEqual:@"moon"] && !large ? 150 : pic, x = side + 14, room = w - left - x - 14, y = 0;
        for (UILabel *l in @[s.name, s.size, s.when]) {
            double high = ceil([l sizeThatFits:CGSizeMake(room, 1000)].height);
            l.frame = CGRectMake(x, y, room, high);
            y += high + 1;
            [s addSubview:l];
        }
        double tall = MAX(y, side == pic ? 64 : side), down = (tall - y) / 2;
        for (UILabel *l in @[s.name, s.size, s.when]) l.frame = CGRectOffset(l.frame, 0, down);
        s.picture.frame = side == pic ? CGRectMake(0, (tall - 64) / 2, side, 64) : CGRectMake(0, (tall - side) / 2, side, side);
        if (side != pic) { s.picture.layer.shadowColor = sovHex(0xFFF6DC, 1).CGColor; s.picture.layer.shadowOpacity = 0.55; s.picture.layer.shadowRadius = 26; s.picture.layer.shadowOffset = CGSizeZero; }
        [s addSubview:s.picture];
        s.bounds = CGRectMake(0, 0, w - left - 14, tall);
        up = before ? up + MAX(half + tall / 2 + 20, kDecade * log10(t.metres / before)) : tall / 2 + 104;             // the first one is over the roofs
        half = tall / 2; before = t.metres;
        [_up addObject:@(up)];
        [_stops addObject:s];
    }
    double height = kUnder + up + 210;
    _world.frame = CGRectMake(0, 0, w, height);
    _scroll.contentSize = _world.bounds.size;
    _sky.bounds = _world.bounds;

    CAGradientLayer *sky = [CAGradientLayer layer];
    sky.frame = _world.bounds;
    NSMutableArray *colors = [NSMutableArray array], *places = [NSMutableArray array];
    for (int i = kAirs - 1; i >= 0; i--) { [colors addObject:(id)sovAir(i, night).CGColor]; [places addObject:@(MIN(MAX([self p_y:[self p_upTo:kAir[i].metres]] / height, 0), 1))]; }
    sky.colors = colors; sky.locations = places;
    [_sky.layer addSublayer:sky];
    [self p_stars:night];
    [self p_clouds:night];
    UIImage *street = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, 150)] imageWithActions:^(UIGraphicsImageRendererContext *c) { sovStreet(w, 150, night); }];
    UIImageView *houses = [[UIImageView alloc] initWithImage:street];
    houses.frame = CGRectMake(0, height - kUnder - 146, w, 150);
    houses.alpha = 0.75;
    [_sky addSubview:houses];
    UIView *ground = [[UIView alloc] initWithFrame:CGRectMake(0, height - kUnder, w, kUnder + 900)];
    ground.backgroundColor = sovHex(night ? 0x0A0C22 : 0x173A66, 1);
    [_sky addSubview:ground];
    for (double x = 10; x < w; x += 44) { UIView *dash = [[UIView alloc] initWithFrame:CGRectMake(x, 16, 24, 3)]; dash.backgroundColor = sovWhite(0.35); dash.layer.cornerRadius = 1.5; [ground addSubview:dash]; }
    if (!large) [self p_ruler];

    _trail = [UIView new];
    _trail.layer.anchorPoint = CGPointMake(0.5, 0);
    _trail.transform = CGAffineTransformMakeScale(1, -1);       // it is counted from the street
    [_world addSubview:_trail];
    for (NSUInteger i = 0; i < _stops.count; i++) {
        SovFarStop *s = _stops[i];
        s.center = CGPointMake(left + s.bounds.size.width / 2, [self p_y:_up[i].doubleValue]);
        [_world addSubview:s];
        s.isAccessibilityElement = YES;
    }
    // Between the world and the Moon.
    double gap = [self p_y:([self p_upTo:4.0075e7] + _up[_up.count - 2].doubleValue) / 2 - 20];
    UILabel *nothing = sovLabel([NSString stringWithFormat:@"Nothing for %@", SovFarLength(384400000 - 40075000, YES)], sovFont(UIFontTextStyleFootnote), sovWhite(0.65));
    double room = w - left - 98 - 14;
    nothing.frame = CGRectMake(left + 98, gap - 10, room, [nothing sizeThatFits:CGSizeMake(room, 1000)].height);
    [_world addSubview:nothing];

    _head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 44, 44)];
    _head.layer.cornerRadius = 22;
    _head.layer.shadowOpacity = 0.35; _head.layer.shadowRadius = 8; _head.layer.shadowOffset = CGSizeMake(0, 3);
    _head.isAccessibilityElement = YES;
    _mark = [[UIImageView alloc] initWithFrame:CGRectInset(_head.bounds, 9, 9)];
    _mark.contentMode = UIViewContentModeScaleAspectFit;
    [_head addSubview:_mark];
    _head.center = CGPointMake(way, 0);
    [_world addSubview:_head];

    [self p_dress];
    _world.accessibilityElements = [@[_head] arrayByAddingObjectsFromArray:_stops];
    self.view.accessibilityElements = @[_caption, _big, _line, _turn, _next, _back, _world];
    [self.view layoutIfNeeded];
    _to = [self p_upTo:[_story metres:_way]];
    BOOL still = UIAccessibilityIsReduceMotionEnabled() || UIAccessibilityIsVoiceOverRunning();
    [self p_put:_flown || still ? _to : 0];
    [self p_look:_at];
    if (still) _flown = YES;
    if (_shown) [self p_fly];                           // the history took longer than the screen
}

// What changes with the thumb and the film.
- (void)p_dress {
    NSDate *now = NSDate.date;
    for (SovFarStop *s in _stops) {
        NSDate *day = [_story passed:s.thing by:_way];
        NSString *when = day ? sovDayName(day, now) : SovFarWhen([_story daysTo:s.thing by:_way], now);
        s.when.text = when;
        s.when.textColor = day ? sovHex(0xFFD36B, 1) : sovWhite(0.85);
        s.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@. %@ %@", s.thing.name, SovFarLength(s.thing.metres, YES), s.thing.note, day ? @"Passed" : @"Comes", when];
    }
    _sayings = [SovFarSaying about:[_story metres:_way]];
    if (_sayings.count > 9) _sayings = [_sayings subarrayWithRange:NSMakeRange(0, 9)];
    _pick = 0;
    BOOL film = _way == SovFarFilm;
    UIImage *tile = sovTile(film);
    _trail.backgroundColor = [UIColor colorWithPatternImage:tile];
    _trail.bounds = CGRectMake(0, 0, tile.size.width, _trail.bounds.size.height);
    _head.backgroundColor = film ? sovHex(0xFFC53D, 1) : UIColor.whiteColor;
    _mark.image = [UIImage systemImageNamed:film ? @"film.fill" : @"hand.thumbsup.fill"];
    _mark.tintColor = film ? sovHex(0x3A2A08, 1) : sovHex(0x1B4F93, 1);
    _head.accessibilityLabel = [NSString stringWithFormat:@"You are here: %@", SovFarLength([_story metres:_way], YES)];
    [self p_say];
}

// One video, or one picture of the film.
static UIImage *sovTile(BOOL film) {
    CGSize size = film ? CGSizeMake(30, 24) : CGSizeMake(18, 34);
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *c) {
        if (!film) {
            UIBezierPath *page = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(1.5, 2, 15, 30) cornerRadius:3.5];
            [sovWhite(0.34) setFill]; [page fill];
            page.lineWidth = 1.2; [sovWhite(0.8) setStroke]; [page stroke];
            return;
        }
        [sovHex(0x1C1710, 1) setFill]; UIRectFill(CGRectMake(0, 0, size.width, size.height));
        [sovWhite(0.85) setFill];
        for (int i = 0; i < 4; i++) for (int side = 0; side < 2; side++) [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(side ? 25.2 : 1.8, 1.3 + 6 * i, 3, 3.4) cornerRadius:0.9] fill];
        [sovHex(0xE9A93A, 1) setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(6.6, 1.6, 16.8, 20.8) cornerRadius:1.6] fill];
        [sovHex(0xFFE2A0, 1) setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(12, 6, 6, 6)] fill];
        [sovHex(0xB9761E, 1) setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(9.4, 14, 11.2, 8.4) cornerRadius:3] fill];
    }];
}

static NSString *sovDayName(NSDate *day, NSDate *now) {
    NSCalendar *c = NSCalendar.currentCalendar;
    if ([c isDate:day inSameDayAsDate:now]) return @"today";
    if ([c isDate:day inSameDayAsDate:[now dateByAddingTimeInterval:-86400]]) return @"yesterday";
    NSDateFormatter *f = [NSDateFormatter new];
    f.locale = SovFarEnglish();
    [f setLocalizedDateFormatFromTemplate:[c component:NSCalendarUnitYear fromDate:day] == [c component:NSCalendarUnitYear fromDate:now] ? @"dMMMM" : @"dMMMMyyyy"];
    return [f stringFromDate:day];
}

#pragma mark What is around it

- (void)p_stars:(BOOL)night {
    double w = _world.bounds.size.width, low = [self p_upTo:night ? 40 : 45000], high = _world.bounds.size.height - kUnder, full = [self p_upTo:300000];
    uint32_t seed = 41;
    for (double from = low; from < high; from += 500) {          // in pieces: one layer of this height would be a very large picture
        UIBezierPath *path[3] = {[UIBezierPath bezierPath], [UIBezierPath bezierPath], [UIBezierPath bezierPath]};
        for (int i = 0; i < 90; i++) {
            double up = from + 500 * sovChance(&seed), x = w * sovChance(&seed), big = sovChance(&seed), keep = sovChance(&seed);
            if (up > high || keep > MIN(MAX((up - low) / (full - low), night ? 0.12 : 0), 1)) continue;
            double r = big > 0.96 ? 1.5 : big > 0.7 ? 0.9 : 0.55;
            [path[(int)(keep * 97) % 3] appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - r, [self p_y:up] - r, 2 * r, 2 * r)]];
        }
        for (int i = 0; i < 3; i++) {
            CAShapeLayer *l = [CAShapeLayer layer];
            l.path = path[i].CGPath;
            l.fillColor = sovHex(i == 2 ? 0xFFEFD6 : 0xDCE8FF, 0.35 + 0.25 * i).CGColor;
            [_sky.layer addSublayer:l];
        }
    }
}
- (void)p_clouds:(BOOL)night {
    double w = _world.bounds.size.width;
    double places[][4] = {{300, 0.9, 0.8, 0.55}, {900, 0.12, 1.1, 0.8}, {1700, 0.78, 1.5, 0.9}, {2600, 0.2, 1.3, 0.8}, {4200, 0.95, 1.2, 0.7}, {7000, 0.3, 1.6, 0.45}, {10500, 0.75, 1.9, 0.3}};
    for (int i = 0; i < 7; i++) {
        UIImageView *c = [[UIImageView alloc] initWithImage:sovCloud()];
        double k = places[i][2];
        c.bounds = CGRectMake(0, 0, 220 * k, 90 * k);
        c.center = CGPointMake(w * places[i][1], [self p_y:[self p_upTo:places[i][0]]] + 46);
        c.alpha = places[i][3] * (night ? 0.16 : 0.5);
        [_sky addSubview:c];
        if (UIAccessibilityIsReduceMotionEnabled()) continue;
        CABasicAnimation *drift = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
        drift.fromValue = @-14; drift.toValue = @14; drift.duration = 17 + 3 * i; drift.autoreverses = YES; drift.repeatCount = HUGE_VALF; drift.removedOnCompletion = NO;
        drift.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [c.layer addAnimation:drift forKey:@"drift"];
    }
}
- (void)p_ruler {
    NSString *system = [SovFarLocale() objectForKey:NSLocaleMeasurementSystem];
    BOOL feet = [system isEqual:@"U.S."], miles = feet || [system isEqual:@"U.K."];
    double last = [SovFarThing all].lastObject.metres;
    UIFont *font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
    UIBezierPath *small = [UIBezierPath bezierPath], *large = [UIBezierPath bezierPath];
    void (^tick)(double, BOOL) = ^(double metres, BOOL label) {
        double y = [self p_y:[self p_upTo:metres]];
        [label ? large : small moveToPoint:CGPointMake(0, y)]; [label ? large : small addLineToPoint:CGPointMake(label ? 14 : 7, y)];
        if (!label) return;
        UILabel *l = sovLabel(SovFarLength(metres, NO), font, sovWhite(0.7));
        l.adjustsFontForContentSizeCategory = NO;
        l.isAccessibilityElement = NO;
        [l sizeToFit];
        l.center = CGPointMake(18 + l.bounds.size.width / 2, y);
        [self->_world addSubview:l];
    };
    double foot = feet ? 0.3048 : 1, mile = miles ? 1609.344 : 1000;
    for (double ten = foot; ten < mile * 0.97; ten *= 10) for (int i = 1; i < 10; i++) if (ten * i < mile * 0.97) tick(ten * i, i == 1);
    for (double ten = mile; ten < last; ten *= 10) for (int i = 1; i < 10; i++) if (ten * i < last) tick(ten * i, i == 1);
    UIBezierPath *both[] = {small, large};
    for (int i = 0; i < 2; i++) {
        CAShapeLayer *l = [CAShapeLayer layer];
        l.path = both[i].CGPath; l.lineWidth = i ? 1.6 : 1; l.fillColor = nil; l.strokeColor = sovWhite(i ? 0.8 : 0.45).CGColor;
        [_world.layer addSublayer:l];
    }
}

#pragma mark Going up

- (void)p_put:(double)up {                              // the thumb is here now
    _at = up;
    double y = [self p_y:up];
    _head.center = CGPointMake(_head.center.x, y);
    _trail.bounds = CGRectMake(0, 0, _trail.bounds.size.width, MAX(up, 0));
    _trail.center = CGPointMake(_head.center.x, [self p_y:0]);
    BOOL there = up >= _to - 0.01;
    double metres = [_story metres:_way];
    for (NSUInteger i = 0; i < _stops.count; i++) _stops[i].passed = there ? _stops[i].thing.metres <= metres : _up[i].doubleValue <= up;
    _big.attributedText = sovBig(there ? metres : MIN([self p_metresAt:up], metres), sovRound(UIFontTextStyleLargeTitle, 42, UIFontWeightBold, 62));
}
- (double)p_offsetFor:(double)up {
    double see = self.view.bounds.size.height - _scroll.contentInset.bottom, y = [self p_y:up] - see * 0.6;
    return MIN(MAX(y, 0), MAX(_scroll.contentSize.height - _scroll.bounds.size.height + _scroll.contentInset.bottom, 0));
}
- (void)p_look:(double)up { _scroll.contentOffset = CGPointMake(0, [self p_offsetFor:up]); [self scrollViewDidScroll:_scroll]; }

- (void)p_fly { if (!_flown && _story && _up.count) { _flown = YES; [self p_flyFrom:0]; } }
- (void)p_flyFrom:(double)up {
    if (!_up.count) return;
    _from = up; _to = [self p_upTo:[_story metres:_way]];
    if (UIAccessibilityIsReduceMotionEnabled() || UIAccessibilityIsVoiceOverRunning()) { [self p_put:_to]; [self p_look:_to]; return; }
    _line.alpha = _next.alpha = _picture.alpha = _turn.alpha = _back.alpha = 0;
    SovFarClock *clock = [SovFarClock new];
    clock->screen = self;
    _began = 0;
    _link = [CADisplayLink displayLinkWithTarget:clock selector:@selector(tick:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)p_frame:(CADisplayLink *)link {
    if (!_began) _began = link.timestamp + 0.25;
    double takes = MIN(1.1 + fabs(_to - _from) / 1500, 3), k = MIN(MAX((link.timestamp - _began) / takes, 0), 1);
    k = k < 0.5 ? 4 * k * k * k : 1 - pow(2 - 2 * k, 3) / 2;
    [self p_put:_from + (_to - _from) * k];
    [self p_look:_at];
    if (k >= 1) [self p_land];
}
- (void)p_land {
    if (!_link) return;
    [_link invalidate]; _link = nil;
    [self p_put:_to];
    [UIView animateWithDuration:0.35 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self->_line.alpha = self->_next.alpha = self->_picture.alpha = self->_turn.alpha = 1; } completion:nil];
    if (self.viewIfLoaded.window) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}
- (void)p_goBack { [_scroll setContentOffset:CGPointMake(0, [self p_offsetFor:_at]) animated:!UIAccessibilityIsReduceMotionEnabled()]; }

#pragma mark Looking around

- (void)p_makeGauge {
    UIVisualEffectView *box = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
    box.layer.cornerRadius = 15; box.layer.cornerCurve = kCACornerCurveContinuous; box.clipsToBounds = YES;
    box.userInteractionEnabled = NO; box.accessibilityElementsHidden = YES;
    box.alpha = 0;
    _gauge = sovLabel(@"", [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _gauge.adjustsFontForContentSizeCategory = NO;
    _gauge.numberOfLines = 1;
    [box.contentView addSubview:_gauge];
    [self.view addSubview:_gaugeBox = box];
}
- (void)scrollViewWillBeginDragging:(UIScrollView *)s { [self p_land]; }
- (void)scrollViewDidScroll:(UIScrollView *)s {
    _sky.center = CGPointMake(_sky.bounds.size.width / 2, _sky.bounds.size.height / 2 - s.contentOffset.y);
    if (!_up.count || _link) return;
    double top = self.view.safeAreaInsets.top, middle = top + (CGRectGetMinY(_panel.frame) - top) / 2, up = _world.bounds.size.height - kUnder - (s.contentOffset.y + middle);
    if (s.isDragging || s.isDecelerating) {
        _gauge.text = up <= 0 ? @"The street" : SovFarLength([self p_metresAt:up], NO);
        [_gauge sizeToFit];
        _gaugeBox.bounds = CGRectMake(0, 0, _gauge.bounds.size.width + 24, 30);
        _gaugeBox.center = CGPointMake(8 + _gaugeBox.bounds.size.width / 2, middle);
        _gauge.center = CGPointMake(CGRectGetMidX(_gaugeBox.bounds), 15);
        [_gaugeBox.layer removeAllAnimations];
        _gaugeBox.alpha = 1;
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(p_hush) object:nil];
        [self performSelector:@selector(p_hush) withObject:nil afterDelay:0.9 inModes:@[NSRunLoopCommonModes]];
        NSInteger at = -1;
        for (NSUInteger i = 0; i < _up.count && _up[i].doubleValue <= up; i++) at = i;
        if (at != _felt) { if (_felt != -1 || at == 0) [[UISelectionFeedbackGenerator new] selectionChanged]; _felt = at; }
    }
    double y = [self p_y:_at] - s.contentOffset.y;
    BOOL away = y < top || y > CGRectGetMinY(_panel.frame);
    if (away) { UIButtonConfiguration *c = _back.configuration; c.title = @"You"; c.image = [UIImage systemImageNamed:y < top ? @"arrow.up" : @"arrow.down"]; if (![_back.configuration.image isEqual:c.image] || !_back.configuration.title) _back.configuration = c; _back.accessibilityLabel = @"Back to where you are"; }
    if ((_back.alpha > 0) != away) [UIView animateWithDuration:0.2 animations:^{ self->_back.alpha = away; }];
}
- (void)p_hush { [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{ self->_gaugeBox.alpha = 0; } completion:nil]; }

#pragma mark For a friend

+ (UIImage *)pictureOf:(SovFarStory *)story way:(SovFarWay)way saying:(SovFarSaying *)saying {
    CGSize size = CGSizeMake(360, 450);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat new];
    format.scale = 3; format.opaque = YES;
    format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef c = context.CGContext;
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(rgb, (__bridge CFArrayRef)@[(id)sovHex(0x050B24, 1).CGColor, (id)sovHex(0x14357A, 1).CGColor, (id)sovHex(0x3D7CC6, 1).CGColor], (CGFloat[]){0, 0.5, 1});
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(0, size.height), 0);
        CGGradientRelease(g); CGColorSpaceRelease(rgb);
        uint32_t seed = 41;
        for (int i = 0; i < 110; i++) {
            double x = sovChance(&seed) * size.width, y = pow(sovChance(&seed), 1.6) * 230, big = sovChance(&seed), r = big > 0.95 ? 1.4 : big > 0.7 ? 0.85 : 0.5;
            [sovWhite((0.25 + 0.6 * sovChance(&seed)) * (1 - y / 250)) setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - r, y - r, 2 * r, 2 * r)] fill];
        }
        [sovCloud() drawInRect:CGRectMake(210, 250, 230, 94) blendMode:kCGBlendModeNormal alpha:0.35];
        [sovCloud() drawInRect:CGRectMake(-80, 190, 230, 94) blendMode:kCGBlendModeNormal alpha:0.22];
        SovFarDraw(saying.thing, saying.ratio, CGRectMake(28, 40, size.width - 56, 186), sovWhite(0.26));
        double metres = [story metres:way];
        __block double y = 246;
        void (^say)(NSAttributedString *, double) = ^(NSAttributedString *text, double after) {
            CGRect r = [text boundingRectWithSize:CGSizeMake(size.width - 56, 200) options:NSStringDrawingUsesLineFragmentOrigin context:nil];
            [text drawWithRect:CGRectMake(28, y, size.width - 56, ceil(r.size.height)) options:NSStringDrawingUsesLineFragmentOrigin context:nil];
            y += ceil(r.size.height) + after;
        };
        NSAttributedString *(^plain)(NSString *, UIFont *, double) = ^(NSString *t, UIFont *f, double a) { return [[NSAttributedString alloc] initWithString:t attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: sovWhite(a)}]; };
        NSMutableAttributedString *big = [sovBig(metres, sovRound(nil, 68, UIFontWeightBold, 0)) mutableCopy];
        [big addAttribute:NSForegroundColorAttributeName value:UIColor.whiteColor range:NSMakeRange(0, big.length)];
        say(plain(way == SovFarThumb ? @"My thumb went" : @"What I watched, on 35 mm film", sovRound(nil, 17, UIFontWeightMedium, 0), 0.9), -4);
        say(big, -2);
        say(plain(saying.text ?: @"Nothing here yet", sovRound(nil, saying.text.length > 44 ? 20 : 24, UIFontWeightSemibold, 0), 1), 0);
        NSAttributedString *foot = plain([sovVideos(story.videos) stringByAppendingString:@" on TikTok"], sovRound(nil, 13, UIFontWeightMedium, 0), 0.85);
        [foot drawAtPoint:CGPointMake(28, size.height - 38)];
    }];
}
@end
