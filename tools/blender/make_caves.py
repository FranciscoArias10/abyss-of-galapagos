"""Submarine caves: flooded lava tubes that run under the seabed (headless Blender).

    blender --background --factory-startup --python tools/blender/make_caves.py -- [cave_id ...] [flags]

flags:
    --voxel=M       grid step in metres (default 0.2; drafts are fine at 0.3)
    --out=DIR       where to write (default assets/caves)
    --plan=PNG      also draw the plan and the side view of the galleries
    --views=PNG     also render a contact sheet of clay views (Cycles)
    --noexport      only the pictures

A cave is the space the water fills. It starts at a collapse: a stretch of the
tube whose roof fell in, open to the sea, with a rim of broken lava crust that
hides the hole Terrain leaves in its mesh. From its floor the galleries go on
under the ground: RUNS are winding tubes given by control points, ROOMS are the
halls where they meet. Everything is one signed distance field, sculpted with
the helpers of make_volcanic_rocks.py, turned into a mesh seen from inside.

Written to assets/caves/:
  <id>.glb    the rock in sections of about SECTION m (Caves loads them one by one
              and gives each its own collision), vertex colours R = occlusion,
              G = loose sand and silt, B = worn edges, A = tone of the lava layer
  <id>.json   what the game needs to know about it: the openings, the centre lines
              with the way left to the exit, the daylight that reaches each metre of
              water ("light"), and places to put life on ("spots")

Blender (x, y, z) is Godot (x, z, -y); z = 0 is the seabed at the rim.
"""
import base64
import json
import math
import os
import sys
import tempfile
import time
import zlib
from concurrent.futures import ThreadPoolExecutor

import bpy
import numpy as np
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_volcanic_rocks as rk
from make_volcanic_rocks import (chisel, ellipsoid_support, fbm, mesh_object, rand_dir, sd_ellipsoid, smax, smin,
                                 smoothstep, surface_nets, vnoise, worley2)

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.abspath(rk.FLAGS["out"]) if "out" in rk.FLAGS else os.path.join(ROOT, "assets", "caves")
VOXEL = float(rk.FLAGS.get("voxel", 0.2))
SECTION = 22.0       # metres of cave in one mesh
HEAVY = 9000         # and never more triangles than these
RIM = 3.8            # how far the crust stands out of the sand round an opening
SKIRT = 5.8          # where the crust has gone under the sand
LIGHT_CELL = 1.0     # step of the daylight grid
ROOM = 0.55          # half the width a diver needs to get through without scraping along
TAU = math.tau


def log(*a):
    print("[caves]", *a, flush=True)


# ================================================================ designs ===
# opening: discs (x, y, r) whose union is the hole in the seabed.
# runs:    galleries, control points (x, y, floor z, half width, height).
# rooms:   (x, y, floor z, half length x, half width y, height, turn in degrees).
# columns: (x, y, floor z, height, radius) where the lava left a pillar.
# rubble:  (x, y, floor z, spread, how many, smallest, largest) blocks fallen from the roof.
# sky:     cracks up to the seabed, too narrow for a diver: (x, y, z they start from, seabed z there, radius).
# silt:    (x, y, radius) stretches whose floor is loose sediment.
# pit:     how deep the walls of the opening go straight down (5.6); bell: how much wider they get on the way.

CAVES = {
    # The canal's cave: a pit, a tube to a hall of fallen blocks and from there a
    # maze on two levels: a great columned chamber, a lower tube where the sharks
    # rest, squeezes that hide the best minerals.
    "cave_canal": dict(
        seed=4101, tris=90000,
        opening=[(-2.4, 0.5, 4.6), (2.6, -0.5, 4.4)],
        runs=[
            [(-12.0, 1.8, -7.0, 2.2, 2.6), (-6.0, 1.0, -8.2, 5.0, 5.8), (1.0, 0.0, -8.6, 6.0, 6.3), (8.0, -0.3, -9.0, 4.6, 5.4),
             (16.0, 0.8, -9.7, 3.6, 4.6), (25.0, 4.2, -10.6, 3.1, 4.2), (33.0, 5.0, -11.4, 2.9, 3.9), (40.0, 2.5, -12.1, 3.6, 4.6),
             (47.0, 0.0, -12.7, 5.0, 5.4)],
            [(52.0, 4.5, -12.8, 3.2, 4.2), (58.0, 12.0, -13.2, 2.5, 3.6), (67.0, 16.0, -13.8, 2.2, 3.2), (77.0, 15.0, -14.6, 2.6, 3.5),
             (86.0, 19.0, -15.2, 2.7, 3.6), (93.0, 28.0, -15.8, 2.4, 3.2), (96.0, 39.0, -16.4, 2.6, 3.6), (102.0, 49.0, -17.0, 3.8, 5.0)],
            [(56.0, -1.0, -12.7, 2.6, 3.4), (64.0, -3.0, -12.5, 2.0, 2.9), (71.0, -6.0, -12.1, 1.5, 2.6), (77.0, -9.0, -11.9, 1.05, 2.4),
             (82.0, -11.5, -12.1, 1.7, 2.7), (88.0, -13.0, -12.4, 3.0, 3.4)],
            [(47.0, -5.0, -12.8, 3.0, 3.8), (50.0, -13.0, -14.6, 2.3, 3.3), (55.0, -20.0, -18.0, 2.1, 3.1), (62.0, -26.0, -21.4, 2.2, 3.1),
             (71.0, -30.0, -23.5, 2.7, 3.6), (82.0, -32.0, -24.3, 3.0, 3.9), (93.0, -29.0, -24.8, 2.7, 3.5), (101.0, -22.0, -25.2, 3.4, 4.2)],
            [(111.0, -8.0, -25.0, 2.6, 3.6), (113.0, 2.0, -23.8, 2.0, 3.1), (115.0, 12.0, -21.2, 1.9, 3.2), (114.5, 23.0, -19.0, 2.0, 3.2),
             (111.0, 35.0, -17.9, 2.4, 3.7), (108.0, 46.0, -17.5, 3.4, 4.6)],
            [(118.0, 64.0, -17.0, 2.8, 3.6), (127.0, 68.0, -16.6, 1.8, 2.8), (134.0, 67.0, -16.4, 1.05, 2.4), (140.0, 64.0, -16.6, 2.0, 3.0),
             (148.0, 57.0, -17.2, 2.7, 3.6), (154.0, 47.0, -17.8, 2.6, 3.4), (156.0, 36.0, -18.4, 2.1, 3.0), (153.0, 28.0, -18.8, 2.4, 3.1), (150.0, 22.0, -19.0, 3.0, 3.5)],
            [(77.0, 13.0, -14.6, 2.0, 2.9), (80.0, 6.0, -14.9, 1.7, 2.7), (87.0, 2.5, -15.4, 1.7, 2.7), (95.0, 5.0, -15.9, 1.9, 2.9),
             (99.0, 14.0, -16.1, 1.8, 2.8), (97.0, 24.0, -16.0, 2.0, 3.0), (93.0, 29.0, -15.8, 2.2, 3.0)],
        ],
        rooms=[(49.0, -0.5, -12.8, 10.0, 8.0, 7.4, 15.0), (106.0, 58.0, -17.5, 15.0, 11.5, 10.5, 25.0), (89.0, -13.5, -12.4, 6.0, 4.6, 4.2, -20.0),
               (109.0, -15.0, -25.4, 11.0, 8.5, 5.6, 30.0), (149.0, 21.0, -19.0, 5.2, 4.6, 3.8, 0.0)],
        columns=[(100.5, 55.0, -17.5, 9.5, 1.15), (109.5, 62.5, -17.5, 9.5, 1.5), (112.0, 53.5, -17.5, 8.5, 0.9), (44.5, 3.6, -12.8, 6.5, 0.9)],
        rubble=[(0.0, 0.0, -8.4, 4.6, 16, 0.5, 1.7), (49.0, -1.0, -12.8, 5.0, 15, 0.7, 2.2), (104.0, 60.0, -17.5, 8.0, 13, 0.6, 2.0),
                (22.0, 3.0, -10.4, 5.0, 6, 0.4, 0.9), (72.0, 15.5, -14.3, 4.0, 5, 0.4, 0.9), (86.0, -31.0, -24.6, 6.0, 7, 0.5, 1.2)],
        silt=[(0.0, 0.0, 9.0), (12.0, 0.0, 8.0), (109.0, -15.0, 12.0), (24.0, 4.0, 5.0)],
    ),
    # The easy one: a short way in to a hall that three cracks in its roof light up, a
    # loop behind it and a crawl to a small room.
    "cave_gruta": dict(
        seed=4207, tris=60000,
        opening=[(-2.0, 0.0, 4.2), (1.8, 0.8, 4.0)],
        runs=[
            [(-9.0, 0.0, -6.5, 2.0, 2.6), (-2.0, 0.0, -8.0, 4.8, 5.6), (5.0, 0.6, -8.8, 4.8, 5.6), (13.0, 2.0, -9.8, 3.6, 4.6), (21.0, 3.0, -10.9, 3.6, 4.6),
             (28.0, 2.0, -11.9, 4.6, 5.4)],
            [(46.0, -4.0, -13.0, 3.0, 4.0), (54.0, -9.0, -13.8, 2.2, 3.3), (62.0, -9.0, -14.8, 2.0, 3.0), (69.0, -3.0, -15.6, 2.4, 3.4), (72.0, 6.0, -16.2, 2.6, 3.6)],
            [(70.0, 17.0, -16.4, 2.2, 3.0), (62.0, 22.0, -15.6, 1.7, 2.8), (53.0, 20.0, -14.6, 1.8, 2.9), (46.0, 13.0, -13.6, 2.2, 3.2), (42.0, 7.0, -13.0, 2.8, 3.8)],
            [(31.0, 8.0, -12.4, 2.4, 3.2), (27.0, 15.0, -13.0, 1.4, 2.7), (24.0, 22.0, -13.6, 1.05, 2.4), (22.0, 29.0, -14.0, 2.2, 3.0)],
        ],
        rooms=[(38.0, 0.0, -12.6, 12.0, 10.0, 8.4, 10.0), (73.0, 12.0, -16.6, 6.5, 5.6, 4.6, 0.0), (22.0, 32.0, -14.2, 4.6, 4.0, 3.6, 0.0)],
        columns=[(45.0, 5.0, -12.6, 6.5, 0.9), (31.5, -5.5, -12.6, 6.0, 0.8)],
        rubble=[(0.0, 0.0, -8.2, 4.2, 14, 0.5, 1.5), (37.0, 0.5, -12.6, 4.5, 14, 0.6, 2.0), (56.0, -9.0, -14.0, 3.0, 4, 0.4, 0.8)],
        sky=[(36.0, 1.5, -6.5, 0.0, 1.25), (41.5, -3.0, -6.5, 0.0, 0.7), (33.0, -4.5, -6.8, 0.0, 0.55)],
        silt=[(0.0, 0.0, 9.0), (37.0, 0.0, 9.0), (73.0, 12.0, 7.0)],
    ),
    # A great lava tube with a collapse at each end and a crack half way: one can swim
    # through it with one breath of a good mask. Under it, a lower tube where sharks rest.
    "cave_tunel": dict(
        seed=4311, tris=90000,
        opening=[(-1.5, 0.0, 4.4), (2.6, 0.6, 4.0), (118.0, -10.0, 3.9), (121.5, -8.5, 3.7)],
        runs=[
            [(-10.0, 0.5, -7.0, 2.2, 2.8), (0.0, 0.0, -8.4, 5.4, 6.0), (10.0, 0.0, -9.4, 4.4, 5.2), (24.0, 3.0, -10.8, 4.2, 5.0), (38.0, 8.0, -12.0, 4.0, 5.0),
             (52.0, 9.0, -12.8, 4.6, 5.6), (66.0, 4.0, -13.0, 4.0, 5.0), (80.0, -4.0, -12.6, 3.8, 4.8), (94.0, -10.0, -11.4, 4.0, 5.0), (106.0, -11.0, -10.0, 4.4, 5.2),
             (119.0, -9.0, -8.6, 5.2, 6.0), (128.0, -7.0, -7.2, 2.4, 3.0)],
            [(41.0, 5.0, -12.6, 2.8, 3.6), (45.0, -4.0, -15.4, 2.0, 3.1), (53.0, -12.0, -18.6, 2.0, 3.0), (64.0, -17.0, -20.4, 2.4, 3.4), (76.0, -19.0, -21.0, 2.8, 3.8)],
            [(92.0, -24.0, -20.6, 2.2, 3.2), (99.0, -26.0, -18.4, 1.8, 2.9), (105.0, -23.0, -15.4, 1.8, 2.9), (106.5, -15.0, -11.6, 2.6, 3.6)],
            [(60.0, 9.0, -13.0, 2.8, 3.6), (65.0, 17.0, -13.4, 1.8, 2.8), (72.0, 22.0, -13.6, 1.05, 2.4), (79.0, 25.0, -13.8, 1.8, 2.7), (86.0, 26.0, -14.0, 2.6, 3.4)],
        ],
        rooms=[(85.0, -21.0, -21.4, 9.0, 6.5, 5.2, -10.0), (90.0, 26.0, -14.2, 6.0, 5.0, 4.4, 0.0)],
        columns=[(24.5, 5.2, -10.8, 5.0, 0.7), (82.0, -23.5, -21.4, 5.0, 0.9)],
        rubble=[(0.0, 0.0, -8.3, 4.4, 14, 0.5, 1.6), (119.5, -9.2, -8.5, 4.2, 14, 0.5, 1.6), (52.0, 9.0, -12.8, 4.0, 12, 0.6, 1.8), (94.0, -10.0, -11.4, 3.5, 5, 0.4, 0.9)],
        sky=[(52.0, 9.5, -8.6, 0.0, 1.0), (55.0, 7.6, -8.8, 0.0, 0.5)],
        silt=[(0.0, 0.0, 9.0), (119.5, -9.0, 9.0), (85.0, -21.0, 10.0), (52.0, 9.0, 6.0)],
    ),
    # A sinkhole: a shaft that opens into a great bell where a column of light comes down
    # on the fallen roof; galleries go on into the dark from its floor and from a balcony.
    "cave_sima": dict(
        seed=4423, tris=95000, pit=16.5, bell=2.2,
        opening=[(0.0, 0.0, 5.4), (3.0, 1.6, 4.0)],
        runs=[
            [(9.0, 2.0, -26.8, 4.4, 6.0), (19.0, 5.0, -27.4, 3.0, 4.2), (30.0, 4.0, -29.0, 2.5, 3.7), (39.0, -2.0, -31.0, 2.3, 3.5), (47.0, -9.0, -32.6, 3.4, 4.6)],
            [(-8.0, -4.0, -26.8, 3.6, 4.6), (-18.0, -9.0, -26.2, 2.4, 3.6), (-27.0, -11.0, -24.4, 2.0, 3.2), (-35.0, -8.0, -22.8, 1.9, 3.0), (-42.0, -1.0, -22.2, 2.6, 3.6)],
            [(-44.0, 10.0, -21.8, 2.4, 3.2), (-36.0, 16.0, -20.8, 1.9, 3.0), (-26.0, 17.0, -20.6, 1.9, 3.1), (-16.0, 12.0, -20.8, 2.4, 3.6), (-7.0, 7.0, -21.4, 3.2, 4.6)],
            [(60.0, -20.0, -33.8, 2.6, 3.4), (65.0, -26.0, -34.6, 1.05, 2.4), (70.0, -31.0, -35.4, 1.7, 2.6), (75.0, -35.0, -35.9, 2.6, 3.3)],
        ],
        rooms=[(1.0, 0.5, -27.0, 14.0, 12.0, 14.0, 20.0), (55.0, -14.0, -33.6, 10.0, 7.5, 7.0, -35.0), (-48.0, 5.0, -22.6, 7.0, 6.0, 5.0, 0.0), (79.0, -37.5, -36.2, 5.0, 4.4, 4.0, 0.0)],
        columns=[(57.0, -10.5, -33.6, 6.0, 1.0)],
        rubble=[(1.0, 0.5, -26.6, 5.5, 26, 0.6, 2.4), (54.0, -13.0, -33.6, 5.0, 9, 0.5, 1.6), (-27.0, -11.0, -24.4, 3.0, 5, 0.4, 0.8)],
        silt=[(1.0, 0.5, 12.0), (55.0, -14.0, 9.0), (-48.0, 5.0, 7.0)],
    ),
    # The maze: narrow galleries on one level that split and meet again, all alike. Three
    # halls to tell them apart by, three dead ends behind squeezes.
    "cave_laberinto": dict(
        seed=4519, tris=100000,
        opening=[(-1.0, 0.0, 3.4), (1.8, 0.5, 3.2)],
        runs=[
            [(-7.0, 0.5, -7.0, 2.0, 2.6), (0.0, 0.0, -8.2, 4.2, 5.4), (7.0, 0.0, -9.0, 3.2, 4.2), (15.0, 2.0, -10.2, 2.4, 3.4), (23.0, 1.0, -11.2, 2.8, 3.7)],
            [(31.0, 5.0, -12.0, 2.4, 3.3), (34.0, 14.0, -12.6, 1.8, 2.9), (42.0, 20.0, -13.2, 1.9, 3.0), (52.0, 21.0, -13.4, 2.1, 3.1), (60.0, 16.0, -13.4, 2.6, 3.5)],
            [(34.0, -1.0, -12.0, 2.4, 3.3), (43.0, -2.0, -12.6, 1.7, 2.8), (51.0, 2.0, -13.0, 1.6, 2.8), (59.0, 8.0, -13.2, 2.4, 3.2)],
            [(30.0, -4.0, -12.0, 2.4, 3.3), (35.0, -13.0, -12.8, 1.9, 3.0), (44.0, -18.0, -13.6, 1.8, 2.9), (54.0, -17.0, -14.2, 1.9, 3.0), (62.0, -11.0, -14.6, 2.6, 3.5)],
            [(66.0, 9.0, -13.6, 2.4, 3.2), (69.0, 2.0, -14.1, 1.6, 2.8), (68.0, -4.0, -14.6, 2.4, 3.3)],
            [(68.0, 14.0, -13.4, 2.4, 3.2), (78.0, 19.0, -14.0, 1.7, 2.8), (88.0, 20.0, -14.8, 1.8, 2.9), (97.0, 15.0, -15.4, 2.6, 3.5)],
            [(71.0, -10.0, -14.9, 2.4, 3.3), (81.0, -15.0, -15.6, 1.8, 2.9), (91.0, -14.0, -16.0, 1.7, 2.8), (98.0, -6.0, -16.0, 1.8, 2.9), (101.5, 4.0, -15.8, 2.6, 3.5)],
            [(83.0, -15.0, -15.7, 1.8, 2.9), (88.0, -23.0, -16.6, 1.05, 2.4), (94.0, -28.0, -17.2, 1.5, 2.6), (101.0, -30.0, -17.6, 2.5, 3.3)],
            [(44.0, 20.5, -13.2, 1.9, 3.0), (45.0, 29.0, -14.0, 1.4, 2.6), (51.0, 36.0, -14.8, 1.05, 2.4), (59.0, 39.0, -15.4, 1.7, 2.7), (65.0, 37.5, -15.8, 2.4, 3.2)],
            [(106.0, 14.0, -15.8, 2.4, 3.3), (115.0, 20.0, -16.6, 1.6, 2.8), (124.0, 20.0, -17.2, 1.4, 2.6), (131.0, 14.0, -17.6, 2.2, 3.1)],
        ],
        rooms=[(29.0, 0.0, -11.8, 6.4, 5.4, 5.0, 0.0), (64.0, 12.0, -13.5, 5.4, 4.8, 4.6, 0.0), (67.0, -8.0, -14.8, 5.6, 4.8, 4.8, 20.0), (102.0, 10.5, -15.8, 6.8, 5.6, 5.4, 15.0),
               (104.0, -30.0, -17.9, 5.0, 4.2, 4.0, 0.0), (69.0, 36.5, -16.1, 5.0, 4.4, 4.0, 0.0), (134.5, 11.0, -17.9, 4.8, 4.2, 3.9, 0.0)],
        columns=[(29.5, 1.6, -11.8, 4.6, 0.8), (103.5, 8.5, -15.8, 5.0, 0.9)],
        rubble=[(0.0, 0.0, -8.2, 3.6, 12, 0.5, 1.4), (66.0, -8.0, -14.8, 3.2, 8, 0.4, 1.1), (101.0, 12.0, -15.8, 3.4, 9, 0.5, 1.3), (54.0, -17.0, -14.2, 3.0, 4, 0.4, 0.8)],
        silt=[(0.0, 0.0, 7.0), (29.0, 0.0, 6.0), (64.0, 12.0, 6.0), (102.0, 10.0, 6.0)],
    ),
    # The crack: tall and narrow, where the ground split; another crosses it. Slits of
    # light along the top, a high hall at the end and the sharks' den under it.
    "cave_grieta": dict(
        seed=4639, tris=95000, pit=8.4,
        opening=[(-6.0, -0.7, 1.9), (-2.6, 0.0, 2.35), (1.4, 0.4, 2.45), (5.4, 0.2, 2.0)],
        runs=[
            [(-10.0, -1.0, -11.5, 1.5, 7.2), (-2.0, 0.0, -14.0, 2.4, 9.6), (6.0, 0.4, -15.4, 2.3, 10.2), (14.0, -0.5, -17.0, 1.9, 9.6), (24.0, -3.0, -19.0, 1.6, 9.0),
             (34.0, -4.0, -21.0, 1.7, 9.0), (44.0, -2.0, -22.6, 2.1, 9.6), (51.0, 1.0, -23.6, 3.0, 10.0)],
            [(25.0, 12.0, -16.4, 1.3, 6.5), (24.0, 5.0, -17.8, 1.5, 8.0), (24.0, -4.0, -19.0, 1.7, 9.0), (25.0, -14.0, -20.2, 1.5, 8.0), (28.0, -24.0, -21.6, 1.7, 7.4), (33.0, -32.0, -22.6, 2.6, 6.2)],
            [(43.0, -35.0, -23.2, 2.4, 3.3), (51.0, -30.0, -24.0, 1.5, 2.7), (57.0, -21.0, -24.6, 1.6, 2.8), (59.0, -11.0, -24.8, 2.0, 3.2), (58.0, -4.0, -24.7, 2.8, 4.2)],
            [(25.0, 11.0, -16.6, 1.4, 6.0), (28.0, 20.0, -17.2, 1.05, 3.8), (34.0, 26.0, -18.0, 1.5, 3.1), (41.0, 28.5, -18.8, 2.4, 3.3)],
            [(64.0, 6.0, -24.9, 2.8, 3.8), (73.0, 11.0, -26.0, 2.0, 3.0), (82.0, 12.0, -27.0, 1.9, 3.0), (90.0, 8.0, -27.7, 2.6, 3.5)],
        ],
        rooms=[(58.0, 3.0, -24.7, 9.0, 6.4, 12.0, 10.0), (37.0, -36.0, -23.1, 7.0, 5.5, 5.8, -20.0), (46.0, 29.0, -19.1, 5.4, 4.6, 4.2, 0.0), (97.0, 4.0, -28.1, 8.4, 6.6, 5.4, -25.0)],
        columns=[],
        rubble=[(0.0, 0.0, -14.4, 5.0, 14, 0.4, 1.2), (58.0, 3.0, -24.7, 5.0, 14, 0.6, 1.9), (24.0, -3.0, -19.0, 3.0, 6, 0.4, 0.9), (37.0, -36.0, -23.1, 4.0, 7, 0.4, 1.2)],
        sky=[(15.0, -0.7, -9.0, 0.0, 0.5), (18.0, -1.4, -9.8, 0.0, 0.4), (33.5, -4.0, -13.5, 0.0, 0.5)],
        silt=[(0.0, 0.0, 8.0), (97.0, 4.0, 9.0), (58.0, 3.0, 7.0)],
    ),
}


def curve(points, step=1.5):
    """Catmull-Rom through the control points, a point every `step` metres."""
    P = np.asarray(points, np.float64)
    ext = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1:i + 3]
        n = max(2, int(np.linalg.norm((p2 - p1)[:3]) / step))
        t = (np.arange(n) / n)[:, None]
        out.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(P[-1:])
    c = np.vstack(out)
    c[:, 3] = np.maximum(c[:, 3], P[:, 3].min())
    c[:, 4] = np.maximum(c[:, 4], P[:, 4].min())
    return c


class Cave:
    ARCH = 0.36          # height of the widest part of a gallery over its floor

    def __init__(self, cid, d):
        self.id, self.seed, self.tris = cid, d["seed"], d["tris"]
        rng = np.random.default_rng(self.seed)
        self.opening = [tuple(map(float, o)) for o in d["opening"]]
        self.pit, self.bell = float(d.get("pit", 5.6)), float(d.get("bell", 0.0))
        self.exits = []           # discs that touch make one way out: (x, y) of its middle
        left = list(self.opening)
        while left:
            one = [left.pop(0)]
            for o in list(left):
                if any(math.hypot(o[0] - q[0], o[1] - q[1]) < o[2] + q[2] for q in one):
                    one.append(o)
                    left.remove(o)
            self.exits.append((sum(o[0] for o in one) / len(one), sum(o[1] for o in one) / len(one)))
        self.sky = [tuple(map(float, o)) for o in d.get("sky", [])]
        self.rooms = [tuple(map(float, r)) for r in d["rooms"]]
        self.columns = [tuple(map(float, c)) for c in d.get("columns", [])]
        self.silt = [tuple(map(float, s)) for s in d.get("silt", [])]
        self.lines = [curve(r) for r in d["runs"]]
        a, b, s0 = [], [], []
        for ln in self.lines:
            leg = np.linalg.norm(np.diff(ln[:, :3], axis=0), axis=1)
            a.append(ln[:-1])
            b.append(ln[1:])
            s0.append(np.concatenate([[0.0], np.cumsum(leg)[:-1]]))
        self.a, self.b = np.vstack(a), np.vstack(b)
        self.s0 = np.concatenate(s0)
        self.run = np.concatenate([np.full(len(x), i) for i, x in enumerate(a)])
        self.leg = np.linalg.norm((self.b - self.a)[:, :3], axis=1)
        self.blocks = []
        for x, y, zf, spread, n, r0, r1 in d.get("rubble", []):
            for _ in range(int(n)):
                q = spread * math.sqrt(rng.uniform(0, 1))
                t = rng.uniform(0, TAU)
                r = (r0 + (r1 - r0) * rng.uniform(0, 1) ** 2.2) * np.array([rng.uniform(0.8, 1.25), rng.uniform(0.7, 1.0), rng.uniform(0.5, 0.8)])
                self._block(rng, (x + q * math.cos(t), y + q * math.sin(t), zf + r[2] * rng.uniform(0.25, 0.7)), r)
        for i in range(11):       # slabs of the fallen crust lying round the hole
            ox, oy, orad = self.opening[i % len(self.opening)]
            t = TAU * (i + rng.uniform(-0.4, 0.4)) / 11.0
            q = orad + rng.uniform(1.4, 3.0)
            r = rng.uniform(0.6, 1.35) * np.array([rng.uniform(0.9, 1.3), rng.uniform(0.7, 1.0), rng.uniform(0.4, 0.65)])
            c = (ox + q * math.cos(t), oy + q * math.sin(t), 0.45 + r[2] * 0.3)
            if self.open_at(np.array([c[0]]), np.array([c[1]]))[0] > 0.8:
                self._block(rng, c, r)
        self.hang = []            # lava drips under the roofs: (x, y, roof z, length, radius)
        for i in range(0, len(self.a), 1):
            if rng.uniform() < 0.33:
                x, y, zf, w, h = self.a[i]
                q = w * rng.uniform(-0.6, 0.6)
                nx, ny = -(self.b[i] - self.a[i])[1], (self.b[i] - self.a[i])[0]
                nl = math.hypot(nx, ny) or 1.0
                roof = zf + h * self.ARCH + h * (1 - self.ARCH) * math.sqrt(max(0.05, 1 - (q / w) ** 2))
                self.hang.append((x + nx / nl * q, y + ny / nl * q, roof + 0.3, rng.uniform(0.5, 1.2), rng.uniform(0.17, 0.32)))
        for x, y, zf, rx, ry, h, _t in self.rooms:
            for _ in range(int(rx * ry / 5.0)):
                q, t = math.sqrt(rng.uniform(0, 0.6)), rng.uniform(0, TAU)
                roof = zf + h * self.ARCH + h * (1 - self.ARCH) * math.sqrt(1 - q * q)
                self.hang.append((x + rx * q * math.cos(t), y + ry * q * math.sin(t), roof + 0.4, rng.uniform(0.7, 2.0), rng.uniform(0.22, 0.45)))
        # layers of lava the walls cut through
        lb = [-40.0]
        while lb[-1] < 3.0:
            lb.append(lb[-1] + rng.uniform(0.55, 1.25))
        self.lb = np.array(lb, np.float32)
        self.lo_ = rng.uniform(-1.0, 1.0, len(lb)).astype(np.float32)
        self.tone = rng.uniform(0.0, 1.0, len(lb)).astype(np.float32)
        lo = np.min(np.vstack([self.a[:, :2] - self.a[:, 3:4], self.b[:, :2] - self.b[:, 3:4],
                               [[r[0] - max(r[3], r[4]), r[1] - max(r[3], r[4])] for r in self.rooms],
                               [[o[0] - o[2] - SKIRT - 3.6, o[1] - o[2] - SKIRT - 3.6] for o in self.opening]]), axis=0) - 2.5
        hi = np.max(np.vstack([self.a[:, :2] + self.a[:, 3:4], self.b[:, :2] + self.b[:, 3:4],
                               [[r[0] + max(r[3], r[4]), r[1] + max(r[3], r[4])] for r in self.rooms],
                               [[o[0] + o[2] + SKIRT + 3.6, o[1] + o[2] + SKIRT + 3.6] for o in self.opening]]), axis=0) + 2.5
        zlo = min(self.a[:, 2].min(), min(r[2] for r in self.rooms)) - 2.5
        self.lo, self.hi = np.array([lo[0], lo[1], zlo]), np.array([hi[0], hi[1], 3.2])

    def _block(self, rng, c, r):
        planes = []
        for _ in range(8):
            n = rand_dir(rng, -0.6, 1.0)
            planes.append((n, float(np.dot(n, c)) + ellipsoid_support(r, n) * rng.uniform(0.6, 0.85)))
        self.blocks.append((np.asarray(c), np.asarray(r), planes))

    # ---- the field

    def open_at(self, x, y):
        """Plan distance to the opening (negative over it)."""
        d = None
        for ox, oy, r in self.opening:
            q = np.sqrt((x - ox) ** 2 + (y - oy) ** 2) - r
            d = q if d is None else smin(d, q, 1.5)
        return d

    def layer(self, z):
        """Offset of the lava layer at height z and how close its joint is."""
        i = np.clip(np.searchsorted(self.lb, z, side="right") - 1, 0, len(self.lb) - 2)
        t = z - self.lb[i]
        top = self.lb[i + 1] - z
        w = smoothstep(0.0, 0.16, top)
        return self.lo_[i + 1] + (self.lo_[i] - self.lo_[i + 1]) * w, np.exp(-(np.minimum(t, top) / 0.09) ** 2), i

    def crust(self, x, y):
        """Height of the broken lava crust round the openings and the cracks."""
        s = self.seed
        xy = np.stack([x, y], axis=1)
        q3 = np.stack([x, y, np.zeros_like(x)], axis=1)
        w = fbm(q3, 0.35, 2, s + 31)
        d = self.open_at(x, y)
        for q in self.sky:
            d = np.minimum(d, np.hypot(x - q[0], y - q[1]) - q[4])
        f1, f2, cid = worley2(xy + np.stack([w, -w], axis=1) * 0.9, 0.34, s + 33)
        top = 0.36 + (cid - 0.5) * 0.55 + 0.30 * fbm(q3, 0.4, 3, s + 35) - 0.28 * np.exp(-((f2 - f1) / 0.16) ** 2)
        top = top - 0.35 * smoothstep(1.6, 0.0, d)
        # it reaches farther out on some sides, where the flow still lies bare
        far = 3.6 * smoothstep(0.0, 0.45, fbm(q3, 0.085, 2, s + 37))
        edge = d - far - 0.5 * np.clip(w, -1.0, 0.0)
        return top * (1.0 - smoothstep(RIM - 0.6, RIM + 0.9, edge)) - 1.4 * smoothstep(RIM + 0.1, SKIRT - 0.2, edge)

    def void(self, P, segs, rooms):
        """Distance to the walls of the galleries and halls, negative in the water."""
        s = self.seed
        x, y, z = P[:, 0], P[:, 1], P[:, 2]
        px = x + 0.7 * fbm(P, 0.10, 2, s + 1)
        py = y + 0.7 * fbm(P, 0.10, 2, s + 2)
        flat = np.stack([x, y, np.zeros_like(x)], axis=1)
        nw = 0.50 * fbm(P, 0.23, 3, s + 3) + 0.16 * (np.abs(fbm(P, 0.7, 2, s + 4)) * 2.4 - 0.4)
        nf = 0.26 * fbm(flat, 0.33, 3, s + 5)
        d = np.full(len(P), 50.0, np.float32)
        for r in np.unique(self.run[segs]) if len(segs) else ():
            dh = np.full(len(P), 1e6, np.float32)
            zf, w, h, arc, side = (np.zeros(len(P), np.float32) for _ in range(5))
            for i in segs[self.run[segs] == r]:
                a, b = self.a[i], self.b[i]
                bx, by = b[0] - a[0], b[1] - a[1]
                L2 = max(bx * bx + by * by, 1e-6)
                t = np.clip(((px - a[0]) * bx + (py - a[1]) * by) / L2, 0.0, 1.0).astype(np.float32)
                dx, dy = px - a[0] - bx * t, py - a[1] - by * t
                q = np.sqrt(dx * dx + dy * dy)
                m = q < dh
                dh = np.where(m, q, dh)
                zf = np.where(m, a[2] + (b[2] - a[2]) * t, zf)
                w = np.where(m, a[3] + (b[3] - a[3]) * t, w)
                h = np.where(m, a[4] + (b[4] - a[4]) * t, h)
                arc = np.where(m, self.s0[i] + self.leg[i] * t, arc)
                side = np.where(m, np.sign(bx * dy - by * dx), side)
            v = z - zf
            # benches along the foot of the walls, left by the last lava that ran here
            sp = np.stack([arc * 0.075, side * 5.3 + r * 3.1, np.zeros_like(arc)], axis=1)
            bn = np.clip(vnoise(sp, s + 6) * 1.7 - 0.35, 0.0, 1.0)
            hb = 0.24 * h + 0.35 * (vnoise(sp + 11.0, s + 7) - 0.5)
            we = w - np.minimum(0.34 * w, 1.0) * bn * (1.0 - smoothstep(hb - 0.10, hb + 0.14, v)) \
                - 0.10 * w * (1.0 - smoothstep(0.50 * h - 0.08, 0.50 * h + 0.10, v)) * vnoise(sp + 23.0, s + 8)
            up = (v - self.ARCH * h) / ((1.0 - self.ARCH) * h)
            up = np.where(up < 0.0, up * 0.62, up)
            q = (np.sqrt((dh / we) ** 2 + up * up) - 1.0) * np.minimum(we, 0.64 * h) + nw * np.clip(w / 2.6, 0.35, 1.15)
            d = smin(d, smax(q, zf + nf * np.clip(w / 2.6, 0.5, 1.1) - z, 0.45), 0.9)
        for i in rooms:
            cx, cy, zf, rx, ry, h, turn = self.rooms[i]
            c, si = math.cos(math.radians(turn)), math.sin(math.radians(turn))
            u, w = (px - cx) * c + (py - cy) * si, -(px - cx) * si + (py - cy) * c
            lob = 1.0 + 0.22 * fbm(flat, 0.09, 2, s + 40 + i)
            up = (z - zf - self.ARCH * h) / ((1.0 - self.ARCH) * h)
            up = np.where(up < 0.0, up * 0.5, up)
            q = (np.sqrt((u / rx) ** 2 + (w / ry) ** 2 + up * up) / lob - 1.0) * min(rx, ry, 0.64 * h) + nw * 1.5
            d = smin(d, smax(q, zf + nf * 1.5 - z, 0.5), 1.1)
        return d

    def rock(self, P, segs, rooms, cols, blocks, hang, top):
        """Signed distance of the rock: negative inside it."""
        s = self.seed
        x, y, z = P[:, 0], P[:, 1], P[:, 2]
        v = self.void(P, segs, rooms) if len(segs) or len(rooms) else np.full(len(P), 50.0, np.float32)
        off, joint, _ = self.layer(z + 0.25 * fbm(P, 0.16, 2, s + 9))
        if top:
            dp = self.open_at(x, y)
            near = dp < 3.0 + self.bell
            if near.any():
                Q = P[near]
                fade = smoothstep(-self.pit - 0.9, -self.pit + 1.6, Q[:, 2])      # its walls go down as far as the tube
                lip = 0.45 + 0.55 * smoothstep(-0.8, -2.0, Q[:, 2])     # Terrain's sheet ends right behind the edge
                o = dp[near] + lip * (0.42 * off[near] + 0.55 * fbm(Q, 0.33, 3, s + 21)) - 0.16 * joint[near] + 0.2 * np.abs(fbm(Q, 0.9, 2, s + 22)) \
                    + 0.5 * smoothstep(0.4, -2.0, Q[:, 2]) - 0.9 * smoothstep(-2.0, -3.4, Q[:, 2]) * fade \
                    - self.bell * smoothstep(-3.0, -self.pit, Q[:, 2])
                v[near] = smin(v[near], smax(o, -self.pit - Q[:, 2], 0.8), 0.7)
            for sx, sy, z0, z1, r in self.sky:
                q = np.hypot(x - sx + 0.5 * fbm(P, 0.2, 2, s + 24), y - sy) - r * (1.0 + 0.5 * fbm(P, 0.6, 2, s + 25))
                v = smin(v, np.maximum(q, z0 - z), 0.5)
        # the layers show as ledges and seams on every wall
        band = np.abs(v) < 0.9
        v[band] += 0.10 * off[band] - 0.07 * joint[band]
        d = -v
        for i in cols:
            cx, cy, zf, h, r = self.columns[i]
            mid = zf + h * 0.45
            q = np.hypot(x - cx + 0.3 * fbm(P, 0.3, 2, s + 50 + i), y - cy) - r * (1.0 + 0.07 * np.clip(np.abs(z - mid) - 0.12 * h, 0.0, 9.0) ** 2)
            q = q + 0.35 * fbm(P, 0.55, 3, s + 60 + i)
            d = smin(d, np.maximum(np.maximum(q, z - zf - h - 2.0), zf - 1.0 - z), 0.6)
        for i in hang:
            hx, hy, hz, ln, r = self.hang[i]
            h = np.clip((hz - z) / ln, 0.0, 1.0)
            q = np.sqrt((x - hx) ** 2 + (y - hy) ** 2 + (z - (hz - ln * h)) ** 2) - r * (1.0 - 0.8 * h)
            d = smin(d, q, 0.28)
        for i in blocks:
            c, r, planes = self.blocks[i]
            d = smin(d, chisel(sd_ellipsoid(P, c, r), P, planes, 0.05) + 0.05 * fbm(P, 1.1, 2, s + 70), 0.1)
        if top:
            roof = z - self.crust(x, y)
            d = smax(d, roof, 0.18)
            for i in blocks:                      # the slabs that lie on the crust
                c, r, planes = self.blocks[i]
                if c[2] > -1.0:
                    d = smin(d, chisel(sd_ellipsoid(P, c, r), P, planes, 0.05), 0.12)
        band = np.abs(d) < 0.5
        if band.any():
            Q = P[band]
            d[band] += 0.05 * fbm(Q, 1.0, 3, s + 80)
        return d

    # ---- the grid

    def grid(self, h):
        """The field on a grid of step h, worked out in blocks: only those the walls
        can cross are done point by point."""
        nb = 20
        n = (np.ceil((self.hi - self.lo) / h).astype(int) // nb + 1) * nb
        d = np.full(tuple(n), -4.0, np.float32)
        half = h * nb * 0.5
        hd = half * math.sqrt(3.0)
        mid = (self.a[:, :3] + self.b[:, :3]) * 0.5
        mid[:, 2] += self.a[:, 4] * 0.5
        srad = self.leg * 0.5 + np.maximum(self.a[:, 3], self.a[:, 4] * 0.5) + 2.6
        rc = np.array([(r[0], r[1], r[2] + r[5] * 0.4) for r in self.rooms])
        rr = np.array([(max(r[3], r[4]) + 3.5, r[5] * 0.7 + 3.0) for r in self.rooms])
        bc = np.array([b[0] for b in self.blocks]).reshape(-1, 3)
        br = np.array([max(b[1]) + 0.6 for b in self.blocks])
        hc = np.array([(q[0], q[1], q[2] - q[3] * 0.5) for q in self.hang]).reshape(-1, 3)
        hr = np.array([q[3] * 0.5 + 0.9 for q in self.hang])
        cc = np.array([(c[0], c[1]) for c in self.columns]).reshape(-1, 2)
        ax = [(self.lo[k] + h * np.arange(n[k])).astype(np.float32) for k in range(3)]

        def block(ijk):
            i, j, k = ijk
            c = self.lo + h * (np.array(ijk) + (nb - 1) * 0.5)
            segs = np.nonzero(np.linalg.norm(mid - c, axis=1) < srad + hd)[0]
            rooms = np.nonzero((np.hypot(*(rc[:, :2] - c[:2]).T) < rr[:, 0] + half * 1.42) & (np.abs(rc[:, 2] - c[2]) < rr[:, 1] + half))[0] if len(rc) else []
            top = c[2] > min(-self.pit, *[q[2] for q in self.sky], 0.0) - 2.4 - half and (self.open_at(np.array([c[0]]), np.array([c[1]]))[0] < SKIRT + 5.0 + half * 1.42
                                          or any(math.hypot(c[0] - q[0], c[1] - q[1]) < q[4] + SKIRT + 5.0 + half * 1.42 for q in self.sky))
            if not len(segs) and not len(rooms) and not top:
                return 0
            blocks = np.nonzero(np.linalg.norm(bc - c, axis=1) < br + hd)[0]
            hang = np.nonzero(np.linalg.norm(hc - c, axis=1) < hr + hd)[0]
            cols = np.nonzero(np.hypot(*(cc - c[:2]).T) < 5.0 + half * 1.42)[0] if len(cc) else []
            # a few points first: is any wall near?
            probe = c + (np.stack(np.meshgrid(*[(-1, 0, 1)] * 3, indexing="ij"), -1).reshape(-1, 3) * half)
            q = self.rock(probe.astype(np.float32), segs, rooms, cols, blocks, hang, top)
            if np.abs(q).min() > half * 1.1 and (q > 0).all() == (q > 0).any():
                d[i:i + nb, j:j + nb, k:k + nb] = q[13]
                return 0
            X, Y, Z = np.meshgrid(ax[0][i:i + nb], ax[1][j:j + nb], ax[2][k:k + nb], indexing="ij")
            P = np.stack([X.ravel(), Y.ravel(), Z.ravel()], axis=1)
            d[i:i + nb, j:j + nb, k:k + nb] = self.rock(P, segs, rooms, cols, blocks, hang, top).reshape(X.shape)
            return 1
        jobs = [(i, j, k) for i in range(0, n[0], nb) for j in range(0, n[1], nb) for k in range(0, n[2], nb)]
        with ThreadPoolExecutor(6) as ex:
            done = sum(ex.map(block, jobs, chunksize=16))
        log("%s: grid %s, %d of %d blocks" % (self.id, "x".join(map(str, n)), done, len(jobs)))
        return d

    # ---- the way out

    def way(self):
        """Points along the centre lines (x, y, z at mid height, half width, height) with
        the distance left to the exit, over the shortest way through the galleries."""
        pts, run = [], []
        for r, ln in enumerate(self.lines):
            q = ln.copy()
            q[:, 2] += q[:, 4] * 0.45
            pts.append(q)
            run += [r] * len(q)
        for i, (x, y, zf, rx, ry, h, _t) in enumerate(self.rooms):
            pts.append(np.array([[x, y, zf + h * 0.35, min(rx, ry), h]]))
            run.append(-1 - i)
        P, run = np.vstack(pts), np.array(run)
        D = np.linalg.norm(P[:, None, :3] - P[None, :, :3], axis=2)
        link = (np.abs(np.subtract.outer(np.arange(len(P)), np.arange(len(P)))) == 1) & (run[:, None] == run[None])
        # galleries join where their waters touch
        reach = np.maximum(P[:, None, 3], P[None, :, 3]) + 1.2
        link |= (run[:, None] != run[None]) & (D < reach)
        for i, (x, y, zf, rx, ry, h, turn) in enumerate(self.rooms):          # what opens onto a hall
            c, si = math.cos(math.radians(turn)), math.sin(math.radians(turn))
            dx, dy = P[:, 0] - x, P[:, 1] - y
            on = np.sqrt(((dx * c + dy * si) / (rx + 2.6)) ** 2 + ((-dx * si + dy * c) / (ry + 2.6)) ** 2) < 1.0
            on &= np.abs(P[:, 2] - zf - 0.35 * h) < h * 0.5 + 1.5
            k = int(np.nonzero(run == -1 - i)[0][0])
            link[k, on] = link[on, k] = True
        np.fill_diagonal(link, False)
        W = np.where(link, D, np.inf)
        out = np.full(len(P), np.inf)
        for ex, ey in self.exits:
            first = np.linalg.norm(P[:, :3] - np.array([ex, ey, 0.0]), axis=1)
            out[np.argmin(first)] = first.min()
        for _ in range(len(P)):
            new = np.minimum(out, (W + out[None]).min(axis=1))
            if np.allclose(new, out):
                break
            out = new
        assert np.isfinite(out).all(), "%s: a gallery is not joined to the exit: run %s" % (self.id, sorted(set(run[~np.isfinite(out)])))
        return P, run, out


def check(cave, d, h):
    """A diver can swim everywhere: the water with room for one is flooded from the
    openings, and the middle of every gallery must get wet."""
    st = max(1, int(round(0.4 / h)))
    free = d[::st, ::st, ::st] > ROOM
    c = h * st
    seen = np.zeros_like(free)
    front = []
    for x, y, r in cave.opening:                      # wherever there is room for one in the holes themselves
        k = np.rint((np.array([x, y, -1.5]) - cave.lo) / c).astype(int)
        w = int(r / c)
        at = np.argwhere(free[k[0] - w:k[0] + w + 1, k[1] - w:k[1] + w + 1, k[2]])
        front += [(k[0] - w + a, k[1] - w + b, k[2]) for a, b in at]
    assert front, "%s: its opening is too narrow" % cave.id
    front = np.array(front)
    seen[tuple(front.T)] = True
    n = np.array(free.shape)
    steps = np.array([(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)])
    while len(front):
        q = (front[:, None] + steps[None]).reshape(-1, 3)
        q = q[((q >= 0) & (q < n)).all(1)]
        q = q[free[tuple(q.T)] & ~seen[tuple(q.T)]]
        if not len(q):
            break
        q = np.unique(q, axis=0)
        seen[tuple(q.T)] = True
        front = q
    wet = np.argwhere(seen) * c + cave.lo
    P, run, _out = cave.way()
    dry = {}
    for p, r in zip(P, run):
        if np.min(((wet - p[:3]) ** 2).sum(1)) > 1.3 ** 2:
            dry.setdefault(int(r), []).append([round(float(v), 1) for v in p[:3]])
    assert not dry, "%s: no way through to %s" % (cave.id, dry)
    log("%s: a diver gets everywhere (%d places looked at)" % (cave.id, len(P)))


# =================================================================== light ===

def sample(d, lo, h, P):
    """The grid d at points P, trilinear."""
    q = (P - lo) / h
    n = np.array(d.shape)
    i = np.clip(np.floor(q).astype(np.int64), 0, n - 2)
    f = np.clip(q - i, 0.0, 1.0).astype(np.float32)
    out = np.zeros(len(P), np.float32)
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if c else 1 - f[:, 2])
                out += w * d[i[:, 0] + a, i[:, 1] + b, i[:, 2] + c]
    return out


def daylight(cave, d, h):
    """How much of the light of the open sea reaches each cell of LIGHT_CELL metres:
    what it sees of the openings, and what the water and the walls pass on from cell
    to cell. Rock cells take the light of the water beside them, so the walls can be
    lit from the same grid."""
    c = LIGHT_CELL
    lo = cave.lo.copy()
    n = np.ceil((cave.hi - lo) / c).astype(int) + 1
    n[2] = int(np.ceil((0.0 - lo[2]) / c)) + 2
    X = np.stack(np.meshgrid(*[lo[k] + c * np.arange(n[k]) for k in range(3)], indexing="ij"), -1).reshape(-1, 3)
    void = np.zeros(len(X), np.float32)
    for off in ((0, 0, 0), (.25, .25, .25), (-.25, -.25, .25), (.25, -.25, -.25), (-.25, .25, -.25)):
        void += (sample(d, cave.lo, h, X + np.array(off) * c) > 0.0) / 5.0
    void = void.reshape(tuple(n))
    sea = (X[:, 2] > -0.2).reshape(tuple(n))                      # out in the open
    water = void > 0.35
    # what of the sky each cell sees through the openings: rays through the grid
    idx = np.stack(np.nonzero(water & ~sea), 1)
    dirs = []
    m = 96
    for i in range(m):                                             # the upper half, evenly
        z = (i + 0.5) / m
        t = i * 2.399963
        dirs.append((math.sqrt(1 - z * z) * math.cos(t), math.sqrt(1 - z * z) * math.sin(t), z))
    seen = np.zeros(len(idx), np.float32)
    top = n[2] - 1
    for v in np.array(dirs):
        pos = idx.astype(np.float64)
        live = np.ones(len(idx), bool)
        hit = np.zeros(len(idx), bool)
        for _ in range(90):
            pos[live] += v * 0.8
            q = np.rint(pos).astype(int)
            out = (q[:, 0] < 0) | (q[:, 1] < 0) | (q[:, 0] >= n[0]) | (q[:, 1] >= n[1])
            live &= ~out
            up = live & (q[:, 2] >= top - 1)
            hit |= up
            live &= ~up
            if not live.any():
                break
            k = np.nonzero(live)[0]
            live[k] = water[q[k, 0], q[k, 1], q[k, 2]]
        seen += hit * v[2]
    seen *= 2.0 / m
    direct = np.zeros(tuple(n), np.float32)
    direct[tuple(idx.T)] = seen
    direct[sea] = 1.0
    # the glow that spreads: diffusion with losses, the openings held at 1
    L = direct.copy()
    loss = 0.030
    for _ in range(420):
        acc = np.zeros_like(L)
        cnt = np.zeros_like(L)
        for ax in range(3):
            for sgn in (1, -1):
                w = np.roll(water, sgn, ax)
                acc += np.roll(L, sgn, ax) * w
                cnt += w
        mean = acc / np.maximum(cnt, 1.0)
        L = np.where(water, np.maximum(direct * 0.85, mean * (1.0 - loss)), 0.0)
        L[sea] = 1.0
    L = np.clip(0.55 * direct + 0.45 * L, 0.0, 1.0)
    L[sea] = 1.0
    # out into the rock
    W = water | sea
    for _ in range(2):
        acc = np.zeros_like(L)
        cnt = np.zeros_like(L)
        for ax in range(3):
            for sgn in (1, -1):
                w = np.roll(W, sgn, ax)
                acc += np.roll(L, sgn, ax) * w
                cnt += w
        grow = (~W) & (cnt > 0)
        L[grow] = (acc / np.maximum(cnt, 1.0))[grow]
        W = W | grow
    L[~W] = 1.0
    return L, lo, n, water


def sees_day(cave, d, h, P, run, L, llo, water):
    """For each point of the centre lines, 1 when somebody about there can see a place
    the day reaches: the open water over an opening, or rock the sun may shine on.
    Where it is 0 the game stops drawing the sun and the world outside."""
    rng = np.random.default_rng(cave.seed + 9)
    lit = np.stack(np.nonzero(water & (L > 0.02)), 1)
    lit = llo + lit[(lit % 2 == 0).all(1)] * LIGHT_CELL                      # every other one is enough
    lit = lit[lit[:, 2] < 1.0]
    out = np.zeros(len(P), int)
    n = np.array(d.shape)
    steps = np.linspace(0.02, 0.98, 110)
    for i, p in enumerate(P):
        near = lit[np.linalg.norm(lit - p[:3], axis=1) < 75.0]
        if not len(near):
            continue
        a, u = rng.uniform(0, 2 * np.pi, 10), np.sqrt(rng.uniform(0, 1, 10))
        eyes = p[:3] + np.stack([np.cos(a) * u * p[3] * 0.85, np.sin(a) * u * p[3] * 0.85, rng.uniform(-0.4, 0.42, 10) * p[4]], 1)
        eyes[0] = p[:3]
        for e in eyes:
            q = np.rint((e + (near - e)[:, None, :] * steps[None, :, None] - cave.lo) / h).astype(int)
            over = q[..., 2] >= n[2] - 1
            q = np.clip(q, 0, n - 1)
            free = (d[q[..., 0], q[..., 1], q[..., 2]] > -0.25 * h) | over
            if free[:, 0].any() and free.all(1).any():
                out[i] = 1
                break
    # a few metres before the light shows it has to be there
    D = np.linalg.norm(P[:, None, :3] - P[None, :, :3], axis=2)
    return ((D < 5.0) & (out[None, :] == 1)).any(1).astype(int)


# ==================================================================== mesh ===

def build(cave, h):
    t0 = time.time()
    d = cave.grid(h)
    t1 = time.time()
    # the border is closed by surface_nets only where the rock is open: make it rock
    verts, quads = surface_nets(d, cave.lo, h)
    ctr = verts[quads].mean(axis=1)
    away = cave.open_at(ctr[:, 0].copy(), ctr[:, 1].copy())
    for q in cave.sky:
        away = np.minimum(away, np.hypot(ctr[:, 0] - q[0], ctr[:, 1] - q[1]) - q[4])
    keep = ~((ctr[:, 2] > -1.9) & ((away > SKIRT + 3.6) | ((away > RIM) & (ctr[:, 2] < -1.25))))
    quads = quads[keep]
    # only the walls the sea reaches: no bubbles in the rock, no crumbs in the water
    lab = np.arange(len(verts))
    while True:
        new = lab.copy()
        np.minimum.at(new, quads.ravel(), np.repeat(lab[quads].min(axis=1), 4))
        new = new[new]
        if np.array_equal(new, lab):
            break
        lab = new
    count = np.bincount(lab[quads[:, 0]], minlength=len(verts))
    order = np.argsort(count)[::-1][:6]
    log("%s: pieces of wall (faces): %s" % (cave.id, [(int(count[o]), tuple(np.round(verts[o], 1).tolist())) for o in order if count[o] > 60]))
    ok = lab == order[0]
    index = np.cumsum(ok) - 1
    quads = index[quads[ok[quads[:, 0]]]]
    verts = verts[ok]
    t2 = time.time()
    ob = mesh_object(cave.id, verts, quads)
    s = ob.modifiers.new("smooth", "SMOOTH")
    s.factor, s.iterations = 0.5, 1
    rk.apply_modifiers(ob)
    high = rk.tri_count(ob)
    # finer where daylight shows it: the pit and its rim
    g = ob.vertex_groups.new(name="far")
    co = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    far = smoothstep(3.0, 14.0, np.maximum(cave.open_at(co[:, 0], co[:, 1]), 0.0) + np.maximum(-cave.pit * 0.6 - co[:, 2], 0.0))
    for lvl in range(5):
        ids = np.nonzero(np.rint(far * 4).astype(int) == lvl)[0]
        if len(ids):
            g.add(ids.tolist(), 0.25 + 0.75 * lvl / 4.0, "REPLACE")
    m = ob.modifiers.new("dec", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = min(1.0, cave.tris / high)
    m.vertex_group = "far"
    m.vertex_group_factor = 1.0
    m.use_collapse_triangulate = True
    rk.apply_modifiers(ob)
    low = rk.tri_count(ob)
    log("%s: field %.1fs, nets %.1fs, mesh %.1fs, %d -> %d triangles" % (cave.id, t1 - t0, t2 - t1, time.time() - t2, high, low))
    return d, ob


def arrays(ob):
    me = ob.data
    me.calc_loop_triangles()
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    tri = np.empty(len(me.loop_triangles) * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", tri)
    return co.reshape(-1, 3), tri.reshape(-1, 3)


def dress(cave, d, h, co, tri):
    """Normals and vertex colours of the low mesh, from the field."""
    e = 0.7 * h
    g = np.stack([sample(d, cave.lo, h, co + np.eye(3)[k] * e) - sample(d, cave.lo, h, co - np.eye(3)[k] * e) for k in range(3)], 1)
    gl = np.linalg.norm(g, axis=1, keepdims=True)
    fn = np.cross(co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]])
    vn = np.zeros_like(co)
    for k in range(3):
        np.add.at(vn, tri[:, k], fn)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
    nor = np.where(gl > 1e-4, g / np.maximum(gl, 1e-9), vn)
    nor = np.where(((nor * vn).sum(1) < 0.35)[:, None], vn, nor)      # sharp corners: trust the mesh
    nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
    ao = np.zeros(len(co), np.float32)
    wsum = 0.0
    for r, w in ((0.3, 1.0), (0.6, 0.8), (1.2, 0.55), (2.2, 0.35)):
        ao += w * np.clip(sample(d, cave.lo, h, co + nor * r) / r, 0.0, 1.0)
        wsum += w
    ao = np.clip(ao / wsum, 0.0, 1.0)
    edge = np.clip((0.35 + sample(d, cave.lo, h, co - nor * 0.35)) / 0.35, 0.0, 1.0)
    P, _run, out = cave.way()
    k = np.array([np.argmin(((P[:, :3] - c) ** 2).sum(1)) for c in co]) if len(co) < 2000 else nearest(P[:, :3], co)
    way = out[k]
    flat = np.stack([co[:, 0], co[:, 1], np.zeros(len(co), np.float32)], 1).astype(np.float32)
    patch = fbm(flat, 0.22, 3, cave.seed + 90)
    amount = 1.05 * (1.0 - smoothstep(14.0, 34.0, way)) + 0.30
    for x, y, r in cave.silt:
        amount = np.maximum(amount, 1.1 * (1.0 - smoothstep(r * 0.75, r * 1.15, np.hypot(co[:, 0] - x, co[:, 1] - y))))
    up = smoothstep(0.72, 0.93, nor[:, 2])
    sand = np.clip((amount + patch * 0.9 - 0.35) * 1.8, 0.0, 1.0) * up
    sand = np.where(co[:, 2] > -1.6, np.clip(0.35 + patch, 0.0, 1.0) * up, sand)       # dusting of sand on the rim
    tone = cave.tone[cave.layer(co[:, 2])[2]]
    return nor.astype(np.float32), np.stack([ao, sand, edge, tone], 1).astype(np.float32), way


def nearest(P, Q):
    """Index of the point of P nearest to each point of Q."""
    out = np.empty(len(Q), np.int64)
    for i in range(0, len(Q), 4096):
        q = Q[i:i + 4096]
        out[i:i + 4096] = np.argmin(((q[:, None] - P[None]) ** 2).sum(2), axis=1)
    return out


# ================================================================== output ===

def export(cave, d, h, ob):
    co, tri = arrays(ob)
    nor, rgba, way = dress(cave, d, h, co, tri)
    L, llo, ln, water = daylight(cave, d, h)
    P, run, out = cave.way()
    day = sees_day(cave, d, h, P, run, L, llo, water)
    log("%s: daylight to be seen from %d of %d points" % (cave.id, day.sum(), len(day)))
    bpy.data.objects.remove(ob, do_unlink=True)
    # sections: cells of the plan
    ctr = co[tri].mean(1)
    key = np.floor((ctr[:, :2] - cave.lo[:2]) / SECTION).astype(int)
    code = key[:, 0] * 1000 + key[:, 1]
    big = [c for c in np.unique(code)]
    fresh = 1000000
    while big:                                                         # and halved while they are heavy
        c = big.pop()
        on = np.nonzero(code == c)[0]
        if len(on) <= HEAVY:
            continue
        ax = int(np.argmax(np.ptp(ctr[on], axis=0) * np.array([1.0, 1.0, 1.4])))
        code[on[ctr[on, ax] > np.median(ctr[on, ax])]] = fresh
        big += [c, fresh]
        fresh += 1
    ids, cnt = np.unique(code, return_counts=True)
    centre = {c: ctr[code == c].mean(0) for c in ids}
    for c, k in sorted(zip(ids, cnt), key=lambda t: t[1]):          # crumbs join their neighbour
        if k < 700 and len(centre) > 1:
            other = min((o for o in centre if o != c), key=lambda o: np.linalg.norm(centre[o] - centre[c]))
            code[code == c] = other
            del centre[c]
    made = []
    for n, c in enumerate(sorted(centre)):
        t = tri[code == c]
        used, inv = np.unique(t.ravel(), return_inverse=True)
        me = bpy.data.meshes.new("s%02d" % n)
        me.from_pydata(co[used].tolist(), [], inv.reshape(-1, 3).tolist())
        me.shade_smooth()
        at = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        at.data.foreach_set("color", rgba[used].ravel())
        me.normals_split_custom_set_from_vertices(nor[used].tolist())
        o = bpy.data.objects.new("s%02d-col" % n, me)      # Godot makes its collision on import
        bpy.context.scene.collection.objects.link(o)
        made.append(o)
    os.makedirs(OUT, exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o in made)
    kw = dict(filepath=os.path.join(OUT, cave.id + ".glb"), export_format="GLB", use_selection=True, export_yup=True, export_normals=True,
              export_texcoords=False, export_apply=False, export_materials="NONE")
    props = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    if "export_vertex_color" in props:
        kw["export_vertex_color"] = "ACTIVE"
    if "export_active_vertex_color_when_no_material" in props:
        kw["export_active_vertex_color_when_no_material"] = True
    if "export_all_vertex_colors" in props:
        kw["export_all_vertex_colors"] = False
    bpy.ops.export_scene.gltf(**kw)
    # the light, as the square root (the eye tells the dark apart better), x fastest, then z, then depth
    grid = np.clip(np.rint(np.sqrt(L) * 255.0), 0, 255).astype(np.uint8)
    #   Godot axes: x = x, y = z (Blender), z = -y (Blender)
    g = grid[:, ::-1, :].transpose(1, 2, 0)                          # [godot z][godot y][x]
    box = [llo[0], llo[2], -(llo[1] + (ln[1] - 1) * LIGHT_CELL)]
    info = {
        "id": cave.id,
        "openings": [[round(o[0], 2), round(-o[1], 2), round(o[2], 2)] for o in cave.opening],
        "sky": [[round(q[0], 2), round(-q[1], 2), round(q[4], 2), round(q[3], 2)] for q in cave.sky],
        "rim": [RIM, SKIRT],
        "light": {"min": [round(float(v), 3) for v in box], "cell": LIGHT_CELL, "size": [int(ln[0]), int(ln[2]), int(ln[1])],
                  "data": base64.b64encode(zlib.compress(g.tobytes(), 9)).decode("ascii")},
        # x, y, z (mid height), half width, height, run, metres to the exit, 1 where daylight can be seen
        "way": [[round(float(p[0]), 2), round(float(p[2]), 2), round(float(-p[1]), 2), round(float(p[3]), 2), round(float(p[4]), 2), int(r), round(float(o), 1), int(s)]
                for p, r, o, s in zip(P, run, out, day)],
        "spots": spots(cave, co, tri, nor, rgba, way, L, llo),
    }
    with open(os.path.join(OUT, cave.id + ".json"), "w", encoding="ascii", newline="\n") as f:
        json.dump(info, f, separators=(",", ":"))
    log("%s: %d sections of %d..%d triangles, %d spots, %.0f m of galleries, the farthest corner %.0f m from the exit, glb %.1f MB, json %.0f KB"
        % (cave.id, len(made), min((code == c).sum() for c in centre), max((code == c).sum() for c in centre), len(info["spots"]),
           sum(np.linalg.norm(np.diff(q[:, :3], axis=0), axis=1).sum() for q in cave.lines), out.max(),
           os.path.getsize(os.path.join(OUT, cave.id + ".glb")) / 1e6, os.path.getsize(os.path.join(OUT, cave.id + ".json")) / 1e3))
    return made, L, llo


def spots(cave, co, tri, nor, rgba, way, L, llo):
    """Places for life: spread evenly over the walls, floors and roofs, each with its
    normal, the daylight there and the metres to the exit."""
    rng = np.random.default_rng(cave.seed + 5)
    a, b, c = co[tri[:, 0]], co[tri[:, 1]], co[tri[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) * 0.5
    n = int(area.sum() * 1.1)
    pick = rng.choice(len(tri), n, p=area / area.sum())
    u, v = np.sqrt(rng.uniform(0, 1, n)), rng.uniform(0, 1, n)
    P = a[pick] * (1 - u)[:, None] + b[pick] * (u * (1 - v))[:, None] + c[pick] * (u * v)[:, None]
    fn = np.cross(b - a, c - a)
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-9)
    N = fn[pick] * 0.5 + nor[tri[pick, 0]] * 0.5
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    keep, cells = [], {}
    r = 1.15
    for i in range(n):
        k = tuple(np.floor(P[i] / r).astype(int))
        if any(np.sum((P[j] - P[i]) ** 2) < r * r for dx in (-1, 0, 1) for dy in (-1, 0, 1) for dz in (-1, 0, 1)
               for j in cells.get((k[0] + dx, k[1] + dy, k[2] + dz), ())):
            continue
        cells.setdefault(k, []).append(i)
        keep.append(i)
    out = []
    for i in keep:
        if P[i][2] < -0.6 and cave.open_at(np.array([P[i][0]]), np.array([P[i][1]]))[0] > RIM and P[i][2] > -1.8:
            continue                                                        # under the sand
        q = np.clip(np.rint((P[i] + N[i] * 0.5 - llo) / LIGHT_CELL).astype(int), 0, np.array(L.shape) - 1)
        w = rgba[tri[pick[i], 0]]
        out.append([round(float(P[i][0]), 2), round(float(P[i][2]), 2), round(float(-P[i][1]), 2),
                    round(float(N[i][0]), 2), round(float(N[i][2]), 2), round(float(-N[i][1]), 2),
                    round(float(L[tuple(q)]), 3), round(float(way[tri[pick[i], 0]]), 1), round(float(w[1]), 2), round(float(w[0]), 2)])
    return out


# ================================================================ pictures ===

def plan(cave, d, h, path):
    """Plan and side view of the space, with the floor depths."""
    from bpy import data as D
    w = d > 0.0
    zs = cave.lo[2] + h * np.arange(d.shape[2])
    under = w[:, :, zs < -1.0]
    img = np.full((d.shape[1] + d.shape[2] + 6, d.shape[0], 3), 0.06, np.float32)
    seen = under.any(2)
    first = np.argmax(under, 2)
    tall = under.sum(2) * h
    dep = (cave.lo[2] + h * first) / cave.lo[2]
    col = np.stack([0.95 - 0.75 * dep, 0.75 - 0.25 * dep, 0.35 + 0.6 * dep], -1)
    col *= np.clip(0.45 + tall / 9.0, 0.3, 1.25)[..., None]
    pl = np.where(seen[..., None], col, 0.06).transpose(1, 0, 2)
    op = cave.open_at(*np.meshgrid(cave.lo[0] + h * np.arange(d.shape[0]), cave.lo[1] + h * np.arange(d.shape[1])))
    pl[np.abs(op) < 0.25] = (1.0, 1.0, 1.0)
    for m in range(0, 400, 10):                                             # a tick every 10 m
        i = int((m - cave.lo[0]) / h)
        if 0 <= i < d.shape[0]:
            pl[:4 if m % 50 else 14, i] = 1.0
    img[d.shape[2] + 6:] = pl
    sd = w.any(1).T
    img[:d.shape[2]] = np.where(sd[..., None], np.array([0.35, 0.6, 0.8], np.float32), 0.06)
    im = D.images.new("plan", img.shape[1], img.shape[0], alpha=False)
    px = np.ones(img.shape[:2] + (4,), np.float32)
    px[..., :3] = np.clip(img, 0, 1)
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    log("plan ->", path)


def views(cave, made, path):
    """Clay pictures: the pit from outside, then with a torch along the galleries."""
    dev = rk.setup_cycles()
    scn = bpy.context.scene
    scn.view_settings.view_transform = "Standard"
    tw, th = 560, 360
    scn.render.resolution_x, scn.render.resolution_y = tw, th
    scn.cycles.samples = 24
    scn.cycles.use_denoising = True
    scn.cycles.max_bounces = 3
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.18, 0.5, 0.62, 1.0)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scn.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 3.0, math.radians(6.0)
    sun.rotation_euler = (math.radians(32), math.radians(14), math.radians(-35))
    scn.collection.objects.link(sun)
    mat = bpy.data.materials.new("clay")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.16, 0.15, 0.14, 1.0)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
    for o in made:
        o.data.materials.clear()
        o.data.materials.append(mat)
    # the seabed round the pit, with its hole
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=60, y_subdivisions=60, size=120.0, location=(0, 0, 0))
    sea = bpy.context.active_object
    me = sea.data
    pts = np.array([v.co for v in me.vertices])
    dz = cave.open_at(pts[:, 0], pts[:, 1])
    for v, q in zip(me.vertices, dz):
        v.co.z = -0.35 * (1.0 - float(smoothstep(RIM, SKIRT + 0.5, np.array([q]))[0]))
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    dead = [f for f in bm.faces if min(cave.open_at(np.array([v.co.x]), np.array([v.co.y]))[0] for v in f.verts) < 0.6]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(me)
    bm.free()
    sm = bpy.data.materials.new("sand")
    sm.use_nodes = True
    sm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.37, 0.28, 1.0)
    me.materials.append(sm)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = 20.0
    cam.data.clip_start = 0.05
    scn.collection.objects.link(cam)
    scn.camera = cam
    torch = bpy.data.objects.new("torch", bpy.data.lights.new("torch", "SPOT"))
    torch.data.energy, torch.data.spot_size, torch.data.spot_blend = 900.0, math.radians(75), 0.6
    torch.data.shadow_soft_size = 0.05
    scn.collection.objects.link(torch)
    shots = [((-19, -15, 8.5), (1, 0, -3), 0), ((-9.5, 1.0, 1.6), (6, 0, -5.5), 0), ((-3.5, 1.5, -5.6), (12, 0, -6.8), 1), ((20, 2.0, -7.6), (2, 0, -5.8), 1)]
    P, run, out = cave.way()
    for r, ln in enumerate(cave.lines):                                      # one or two looks down every gallery
        for f in ((0.3, 0.7) if len(ln) > 40 else (0.45,)):
            i = int(len(ln) * f)
            j = min(len(ln) - 1, i + 6)
            shots.append(((ln[i][0], ln[i][1], ln[i][2] + ln[i][4] * 0.5), (ln[j][0], ln[j][1], ln[j][2] + ln[j][4] * 0.42), 2))
    for x, y, zf, rx, ry, hh, t in cave.rooms:
        a = math.radians(t + 180.0)
        shots.append(((x + rx * 0.7 * math.cos(a), y + rx * 0.7 * math.sin(a), zf + hh * 0.4), (x + rx * 0.5 * math.cos(a + math.pi), y + rx * 0.5 * math.sin(a + math.pi), zf + hh * 0.35), 2))
    tiles = []
    for eye, to, lit in shots:
        cam.location = eye
        cam.rotation_euler = (Vector(to) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
        torch.location = Vector(eye) + Vector((0, 0, 0.3))
        torch.rotation_euler = cam.rotation_euler
        torch.hide_render = lit == 0
        torch.data.energy = 300.0 if lit == 1 else 900.0
        tmp = os.path.join(tempfile.gettempdir(), "cave_tile.png")
        scn.render.filepath = tmp
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(tmp)
        px = np.empty(tw * th * 4, np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(th, tw, 4))
        bpy.data.images.remove(img)
    cols = 4
    rows = (len(tiles) + cols - 1) // cols
    sheet = np.full((rows * (th + 4), cols * (tw + 4), 4), 0.1, np.float32)
    for k, t in enumerate(tiles):
        r, c = k // cols, k % cols
        y0 = sheet.shape[0] - (r + 1) * (th + 4)
        sheet[y0:y0 + th, c * (tw + 4):c * (tw + 4) + tw] = t
    sheet[..., 3] = 1.0
    im = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0], alpha=False)
    im.pixels.foreach_set(sheet.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    log("%d views (%s) -> %s" % (len(tiles), dev, path))


if __name__ == "__main__":
    for cid in rk.ONLY or list(CAVES):
        rk.reset()
        t0 = time.time()
        cave = Cave(cid, CAVES[cid])
        d, ob = build(cave, VOXEL)
        check(cave, d, VOXEL)
        if "plan" in rk.FLAGS:
            path = os.path.abspath(rk.FLAGS["plan"])
            plan(cave, d, VOXEL, path if len(rk.ONLY) == 1 else path.replace(".png", "_%s.png" % cid))
        if "noexport" in rk.FLAGS:
            made = [ob]
        else:
            made, _l, _lo = export(cave, d, VOXEL, ob)
        if "views" in rk.FLAGS:
            views(cave, made, os.path.abspath(rk.FLAGS["views"]))
        log("%s done in %.0fs" % (cid, time.time() - t0))
