/* All five stay inside the set past 25,000 steps, checked in Python.
   A point that escapes turns z into infinity, and the chip does
   infinity arithmetic quickly, which would flatter whichever side was
   doing the waiting. The first version of this table had three such
   points and reported the waiting version 3x faster than it is. */
#define NPTS 5
static unsigned char PTS[NPTS][16] = {
    {154,153,153,153,153,153,201,191,154,153,153,153,153,153,185,63},
    {154,153,153,153,153,153,201,191,51,51,51,51,51,51,211,63},
    {154,153,153,153,153,153,185,191,154,153,153,153,153,153,201,63},
    {51,51,51,51,51,51,211,191,154,153,153,153,153,153,217,63},
    {0,0,0,0,0,0,0,0,154,153,153,153,153,153,185,63},
};
