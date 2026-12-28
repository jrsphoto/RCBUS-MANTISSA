# Clifford attractor results

I measured these on the board on 2026-12-26 with the Xosera timer. The parameters were a = -1.4, b = 1.6, c = 1.0 and d = 0.7, starting from x = y = 0.

## Speed

| | Points | Time | Per point | Points per second |
|---|---:|---:|---:|---:|
| software float, no plotting | 4,000 | 20.99 s | 5,249 us | 190 |
| MC68882, no plotting | 200,000 | 97.05 s | 485 us | 2,061 |
| MC68882, with plotting | 200,000 | 123.46 s | 617 us | 1,620 |

The card is 10.8 times faster at the calculation. The software version doesn't plot anything, so I compared it with a build of the card's version that doesn't either (`./build.sh noplot`). I ran fewer points in software because 200,000 would have taken 17 minutes.

## Where the time goes

This is what the software version should take per point, using the times in [performance.md](../../docs/performance.md):

| | |
|---|---:|
| 4 sines and cosines at 1,131 us | 4,524 us |
| 4 multiplies at 63.7 us | 255 us |
| 2 adds at 30.7 us | 61 us |
| predicted | 4,840 us |
| measured | 5,249 us |

The other 409 us is the C loop and function calls.

The card's version sends 22 commands and makes 2 transfers per point. At 485 us, that's about 20 us each. The chip spends roughly 70 us of that on the sines and cosines, and most of the rest is the time it takes to get commands across the 8-bit bus. I'd originally guessed the card would be 20 to 30 times faster, before I knew how much each command cost.

## Plotting

Plotting adds 132 us per point, or 21 percent of the run. The picture is too big for the Z180's program memory, so each point means reading a pixel from video memory and writing it back. Xosera can calculate pixel addresses itself, which might speed this up, but the library doesn't use that yet.

## Bugs along the way

The first picture had a regular grid of blocks in it. My scaling code dropped the low bits of the coordinates, so 119 of the 320 columns and 69 of the 240 rows could never be drawn. `./build.sh cover` now runs the real routine over every possible input and counts the rows and columns that come out.

The next one was almost all the same shade of blue. Most pixels only get hit about seven times, and on a linear color scale that's right at the bottom. It uses a logarithmic scale now.

One two-minute run reported 4.5 seconds. The Xosera timer wraps every 6.55 seconds, and the program was only reading it at the start and end.

Two runs also stopped partway through with no message, at 74,000 and 65,000 points. That was CP/M checking for Ctrl-C while it printed the progress dots. The [demos page](../README.md) explains how to avoid it.
