using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    /// <summary>
    /// Zero-allocation spatial hash grid over the 450m x 450m world (60x60 buckets of 7.5m)
    /// for O(1) unit neighborhood queries, separation, auras, and target scans at 400+ units.
    /// </summary>
    public sealed class UnitSpatialHash
    {
        private const int GridRes = 60;
        private const float CellSize = MapData.MapWorldSize / GridRes; // 450m / 60 = 7.5m
        private const float HalfWorld = MapData.MapHalf;

        private readonly int[] _head = new int[GridRes * GridRes];
        private int[] _next = new int[1024];
        private int _count;

        public void Rebuild(List<UnitEntity> units)
        {
            Array.Fill(_head, -1);
            int n = units.Count;
            if (_next.Length < n) _next = new int[Math.Max(n * 2, 1024)];
            _count = n;

            for (int i = 0; i < n; i++)
            {
                var u = units[i];
                if (u.Hp <= 0f || u.GarrisonedInId >= 0)
                {
                    _next[i] = -1;
                    continue;
                }
                int bx = Math.Clamp((int)((u.X + HalfWorld) / CellSize), 0, GridRes - 1);
                int bz = Math.Clamp((int)((u.Z + HalfWorld) / CellSize), 0, GridRes - 1);
                int bIdx = bz * GridRes + bx;
                _next[i] = _head[bIdx];
                _head[bIdx] = i;
            }
        }

        public void QueryRadius(float x, float z, float radius, List<UnitEntity> units, List<int> results)
        {
            results.Clear();
            int minX = Math.Clamp((int)((x - radius + HalfWorld) / CellSize), 0, GridRes - 1);
            int maxX = Math.Clamp((int)((x + radius + HalfWorld) / CellSize), 0, GridRes - 1);
            int minZ = Math.Clamp((int)((z - radius + HalfWorld) / CellSize), 0, GridRes - 1);
            int maxZ = Math.Clamp((int)((z + radius + HalfWorld) / CellSize), 0, GridRes - 1);
            float rSq = radius * radius;

            for (int bz = minZ; bz <= maxZ; bz++)
            {
                int row = bz * GridRes;
                for (int bx = minX; bx <= maxX; bx++)
                {
                    int idx = _head[row + bx];
                    while (idx >= 0 && idx < _count)
                    {
                        var u = units[idx];
                        float dx = u.X - x;
                        float dz = u.Z - z;
                        if (dx * dx + dz * dz <= rSq)
                            results.Add(idx);
                        idx = _next[idx];
                    }
                }
            }
        }

        public Vec2 ComputeSeparationVelocity(UnitEntity unit, List<UnitEntity> allUnits, float separationStrength = 2.6f, int ignoreUnitId = -1)
        {
            const float minComfortFactor = 2.15f;
            float maxSearch = (unit.Radius + 1.2f) * minComfortFactor;
            int minX = Math.Clamp((int)((unit.X - maxSearch + HalfWorld) / CellSize), 0, GridRes - 1);
            int maxX = Math.Clamp((int)((unit.X + maxSearch + HalfWorld) / CellSize), 0, GridRes - 1);
            int minZ = Math.Clamp((int)((unit.Z - maxSearch + HalfWorld) / CellSize), 0, GridRes - 1);
            int maxZ = Math.Clamp((int)((unit.Z + maxSearch + HalfWorld) / CellSize), 0, GridRes - 1);

            float sx = 0f;
            float sz = 0f;
            int count = 0;

            for (int bz = minZ; bz <= maxZ; bz++)
            {
                int row = bz * GridRes;
                for (int bx = minX; bx <= maxX; bx++)
                {
                    int idx = _head[row + bx];
                    while (idx >= 0 && idx < _count)
                    {
                        var other = allUnits[idx];
                        idx = _next[idx];
                        if (other.Id == unit.Id || other.Id == ignoreUnitId || other.Hp <= 0f || other.GarrisonedInId >= 0) continue;

                        float dx = unit.X - other.X;
                        float dz = unit.Z - other.Z;
                        float desired = (unit.Radius + other.Radius) * minComfortFactor;
                        float distSq = dx * dx + dz * dz;
                        if (distSq < desired * desired)
                        {
                            if (distSq < 1e-6f)
                            {
                                float ang = ((unchecked((uint)unit.Id * 2654435761u)) % 360u) * (MathF.PI / 180f);
                                sx += MathF.Cos(ang);
                                sz += MathF.Sin(ang);
                            }
                            else
                            {
                                float dist = MathF.Sqrt(distSq);
                                float weight = (desired - dist) / desired;
                                sx += (dx / dist) * weight;
                                sz += (dz / dist) * weight;
                            }
                            count++;
                        }
                    }
                }
            }

            if (count == 0) return default;
            float mag = MathF.Sqrt(sx * sx + sz * sz);
            if (mag > 1.0f)
            {
                sx /= mag;
                sz /= mag;
            }
            return new Vec2(sx * separationStrength, sz * separationStrength);
        }
    }

    /// <summary>
    /// Zero-allocation spatial hash grid over the 450m x 450m world for O(1) solid resource
    /// (tree trunk / gold & stone mine) collision & slide queries across 1300+ trees & 400+ units.
    /// Rebuilt only when the obstacle grid changes (startup or tree/mine depletion).
    /// </summary>
    public sealed class ResourceSpatialHash
    {
        private const int GridRes = 60;
        private const float CellSize = MapData.MapWorldSize / GridRes;
        private const float HalfWorld = MapData.MapHalf;

        private readonly int[] _head = new int[GridRes * GridRes];
        private int[] _next = new int[1536];
        private int _count;

        public void Rebuild(List<ResourceNode> resources)
        {
            Array.Fill(_head, -1);
            int n = resources.Count;
            if (_next.Length < n) _next = new int[Math.Max(n * 2, 1536)];
            _count = n;

            for (int i = 0; i < n; i++)
            {
                var r = resources[i];
                if (r.Depleted || r.Amount <= 0f || r.Kind == NatureKind.BerryBush || r.Kind == NatureKind.Deer)
                {
                    _next[i] = -1;
                    continue;
                }
                int bx = Math.Clamp((int)((r.X + HalfWorld) / CellSize), 0, GridRes - 1);
                int bz = Math.Clamp((int)((r.Z + HalfWorld) / CellSize), 0, GridRes - 1);
                int bIdx = bz * GridRes + bx;
                _next[i] = _head[bIdx];
                _head[bIdx] = i;
            }
        }

        public void QueryRadius(float x, float z, float radius, List<ResourceNode> resources, List<int> results)
        {
            results.Clear();
            int minX = Math.Clamp((int)((x - radius + HalfWorld) / CellSize), 0, GridRes - 1);
            int maxX = Math.Clamp((int)((x + radius + HalfWorld) / CellSize), 0, GridRes - 1);
            int minZ = Math.Clamp((int)((z - radius + HalfWorld) / CellSize), 0, GridRes - 1);
            int maxZ = Math.Clamp((int)((z + radius + HalfWorld) / CellSize), 0, GridRes - 1);
            float rSq = radius * radius;
            int n = Math.Min(_count, resources.Count);

            for (int bz = minZ; bz <= maxZ; bz++)
            {
                int row = bz * GridRes;
                for (int bx = minX; bx <= maxX; bx++)
                {
                    int idx = _head[row + bx];
                    while (idx >= 0 && idx < n)
                    {
                        var r = resources[idx];
                        if (!r.Depleted && r.Amount > 0f)
                        {
                            float dx = r.X - x;
                            float dz = r.Z - z;
                            if (dx * dx + dz * dz <= rSq)
                                results.Add(idx);
                        }
                        idx = _next[idx];
                    }
                }
            }
        }
    }

    public sealed class NavGrid
    {
        private const float Sqrt2 = 1.4142135623730951f;
        private const float OctileDiff = Sqrt2 - 2f;
        private static readonly int[] DirX = { 1, -1, 0, 0, 1, 1, -1, -1 };
        private static readonly int[] DirZ = { 0, 0, 1, -1, 1, -1, 1, -1 };
        private static readonly float[] DirCost = { 1f, 1f, 1f, 1f, Sqrt2, Sqrt2, Sqrt2, Sqrt2 };

        public readonly int GridSize;
        public readonly float CellSize;
        public readonly float HalfWorld;
        public readonly byte[] StaticGrid;
        public readonly byte[] Grid;

        private readonly MapData _map;
        private readonly int _totalCells;
        private readonly float[] _gScore;
        private readonly int[] _parent;
        private readonly uint[] _openStamp;
        private readonly uint[] _closedStamp;
        private readonly int[] _heapIdx;
        private readonly float[] _heapF;
        private readonly int[] _heapPos;
        private int _heapSize;
        private uint _stampId = 1;

        // Reusable scratch buffers to keep A* zero-GC
        private readonly List<(int cx, int cz)> _cellPathBuf = new List<(int, int)>(256);
        private readonly List<(int cx, int cz)> _prunedBuf = new List<(int, int)>(128);

        public NavGrid(MapData map)
        {
            _map = map;
            GridSize = map.GridSize;
            CellSize = map.CellSize;
            HalfWorld = map.WorldSize * 0.5f;
            _totalCells = GridSize * GridSize;

            StaticGrid = new byte[_totalCells];
            Grid = new byte[_totalCells];
            for (int i = 0; i < _totalCells; i++)
            {
                byte blocked = map.WalkableStatic[i] == 0 ? (byte)1 : (byte)0;
                StaticGrid[i] = blocked;
                Grid[i] = blocked;
            }

            _gScore = new float[_totalCells];
            _parent = new int[_totalCells];
            _openStamp = new uint[_totalCells];
            _closedStamp = new uint[_totalCells];
            _heapIdx = new int[_totalCells];
            _heapF = new float[_totalCells];
            _heapPos = new int[_totalCells];
        }

        public bool IsCellWalkable(int cx, int cz)
        {
            if (cx < 0 || cz < 0 || cx >= GridSize || cz >= GridSize) return false;
            return Grid[cz * GridSize + cx] == 0;
        }

        public bool IsWorldWalkable(float x, float z)
        {
            var (cx, cz) = _map.WorldToCell(x, z);
            return IsCellWalkable(cx, cz);
        }

        public bool HasWalkablePerimeter(float targetX, float targetZ, float standRadius)
        {
            float r0 = MathF.Max(0.85f, standRadius);
            float r1 = r0 + 0.6f;
            for (int ring = 0; ring < 2; ring++)
            {
                float r = ring == 0 ? r0 : r1;
                for (int i = 0; i < 8; i++)
                {
                    float ang = i * (MathF.PI * 0.25f);
                    float cx = targetX + MathF.Cos(ang) * r;
                    float cz = targetZ + MathF.Sin(ang) * r;
                    if (MathF.Abs(cx) < HalfWorld - 2f && MathF.Abs(cz) < HalfWorld - 2f && IsWorldWalkable(cx, cz))
                        return true;
                }
            }
            return false;
        }

        public void MarkCircle(float x, float z, float radius, bool blocked)
        {
            int minCx = Math.Max(0, (int)MathF.Floor((x - radius + HalfWorld) / CellSize));
            int maxCx = Math.Min(GridSize - 1, (int)MathF.Floor((x + radius + HalfWorld) / CellSize));
            int minCz = Math.Max(0, (int)MathF.Floor((z - radius + HalfWorld) / CellSize));
            int maxCz = Math.Min(GridSize - 1, (int)MathF.Floor((z + radius + HalfWorld) / CellSize));
            float rSq = radius * radius;

            for (int cz = minCz; cz <= maxCz; cz++)
            {
                float wz = -HalfWorld + (cz + 0.5f) * CellSize;
                float dz = wz - z;
                float dzSq = dz * dz;
                int row = cz * GridSize;
                for (int cx = minCx; cx <= maxCx; cx++)
                {
                    float wx = -HalfWorld + (cx + 0.5f) * CellSize;
                    float dx = wx - x;
                    if (dx * dx + dzSq <= rSq)
                    {
                        int idx = row + cx;
                        if (blocked)
                        {
                            if (StaticGrid[idx] == 0) Grid[idx] = 2;
                        }
                        else
                        {
                            Grid[idx] = StaticGrid[idx];
                        }
                    }
                }
            }
        }

        public void MarkOrientedBox(float cxWorld, float czWorld, float halfW, float halfD, float rotY, bool blocked)
        {
            float cosR = MathF.Cos(rotY);
            float sinR = MathF.Sin(rotY);
            float aabbHalfX = MathF.Abs(cosR) * halfW + MathF.Abs(sinR) * halfD;
            float aabbHalfZ = MathF.Abs(sinR) * halfW + MathF.Abs(cosR) * halfD;
            int minCx = Math.Max(0, (int)MathF.Floor((cxWorld - aabbHalfX + HalfWorld) / CellSize));
            int maxCx = Math.Min(GridSize - 1, (int)MathF.Ceiling((cxWorld + aabbHalfX + HalfWorld) / CellSize));
            int minCz = Math.Max(0, (int)MathF.Floor((czWorld - aabbHalfZ + HalfWorld) / CellSize));
            int maxCz = Math.Min(GridSize - 1, (int)MathF.Ceiling((czWorld + aabbHalfZ + HalfWorld) / CellSize));

            for (int cz = minCz; cz <= maxCz; cz++)
            {
                float wz = -HalfWorld + (cz + 0.5f) * CellSize;
                float dz = wz - czWorld;
                int row = cz * GridSize;
                for (int cx = minCx; cx <= maxCx; cx++)
                {
                    float wx = -HalfWorld + (cx + 0.5f) * CellSize;
                    float dx = wx - cxWorld;
                    float lx = dx * cosR - dz * sinR;
                    float lz = dx * sinR + dz * cosR;
                    if (MathF.Abs(lx) <= halfW && MathF.Abs(lz) <= halfD)
                    {
                        int idx = row + cx;
                        if (blocked)
                        {
                            if (StaticGrid[idx] == 0) Grid[idx] = 2;
                        }
                        else
                        {
                            Grid[idx] = StaticGrid[idx];
                        }
                    }
                }
            }
        }

        public void RebuildObstacles(List<BuildingEntity> buildings, List<ResourceNode> resources)
        {
            Array.Copy(StaticGrid, Grid, _totalCells);

            for (int i = 0; i < buildings.Count; i++)
            {
                var b = buildings[i];
                if (b.Hp <= 0f) continue;
                var stats = GameData.GetBuilding(b.Kind);
                if (stats.IsFarm) continue;
                if (b.Kind == BuildingKind.Gate && b.IsConstructed && !b.GateLocked) continue;

                if (b.Kind == BuildingKind.Wall)
                {
                    MarkOrientedBox(b.X, b.Z, 4.30f, 1.12f, b.Rotation, true);
                    continue;
                }
                if (b.Kind == BuildingKind.Gate && b.GateLocked)
                {
                    MarkOrientedBox(b.X, b.Z, 2.85f, 1.45f, b.Rotation, true);
                    continue;
                }
                // Oriented square footprint + unit clearance margin so A* routes cleanly around all 4 building corners!
                float halfExtent = stats.FootprintRadius * 0.96f + 0.45f;
                MarkOrientedBox(b.X, b.Z, halfExtent, halfExtent, b.Rotation, true);
            }

            for (int i = 0; i < resources.Count; i++)
            {
                var r = resources[i];
                if (r.Depleted || r.Amount <= 0f) continue;
                if (r.Kind == NatureKind.BerryBush || r.Kind == NatureKind.Deer) continue;
                float blockRadius = MathF.Max(0.65f, r.Radius * 0.78f);
                MarkCircle(r.X, r.Z, blockRadius, true);
            }
        }

        public bool HasWalkableLine(float x0, float z0, float x1, float z1)
        {
            float dx = x1 - x0;
            float dz = z1 - z0;
            float dist = MathF.Sqrt(dx * dx + dz * dz);
            if (!IsWorldWalkable(x0, z0) || !IsWorldWalkable(x1, z1)) return false;
            if (dist <= 0.65f) return true;
            int steps = (int)MathF.Ceiling(dist / 0.65f);
            float inv = 1f / steps;
            for (int i = 1; i < steps; i++)
            {
                float t = i * inv;
                if (!IsWorldWalkable(x0 + dx * t, z0 + dz * t))
                    return false;
            }
            return true;
        }

        public bool TryFindNearestWalkableCellToward(int goalCx, int goalCz, int fromCx, int fromCz, out int outCx, out int outCz, int maxRadius = 14)
        {
            int startCx = Math.Clamp(goalCx, 0, GridSize - 1);
            int startCz = Math.Clamp(goalCz, 0, GridSize - 1);
            if (IsCellWalkable(startCx, startCz))
            {
                outCx = startCx;
                outCz = startCz;
                return true;
            }

            float bestScore = float.PositiveInfinity;
            int bestCx = -1;
            int bestCz = -1;
            int foundRing = -1;
            for (int r = 1; r <= maxRadius; r++)
            {
                if (foundRing >= 0 && r > foundRing) break;
                for (int dz = -r; dz <= r; dz++)
                {
                    for (int dx = -r; dx <= r; dx++)
                    {
                        if (Math.Abs(dx) != r && Math.Abs(dz) != r) continue;
                        int nx = startCx + dx;
                        int nz = startCz + dz;
                        if (!IsCellWalkable(nx, nz)) continue;
                        if (foundRing < 0) foundRing = r;
                        float dGoal = MathF.Sqrt(dx * dx + dz * dz);
                        float dFrom = MathF.Sqrt((nx - fromCx) * (nx - fromCx) + (nz - fromCz) * (nz - fromCz));
                        float score = dGoal * 4.0f + dFrom * 0.35f;
                        if (score < bestScore)
                        {
                            bestScore = score;
                            bestCx = nx;
                            bestCz = nz;
                        }
                    }
                }
            }
            if (bestCx != -1)
            {
                outCx = bestCx;
                outCz = bestCz;
                return true;
            }
            outCx = startCx;
            outCz = startCz;
            return false;
        }

        public bool TryFindNearestWalkableCell(int cx, int cz, out int outCx, out int outCz, int maxRadius = 14)
        {
            int startCx = Math.Clamp(cx, 0, GridSize - 1);
            int startCz = Math.Clamp(cz, 0, GridSize - 1);
            if (IsCellWalkable(startCx, startCz))
            {
                outCx = startCx;
                outCz = startCz;
                return true;
            }

            int bestDistSq = int.MaxValue;
            int bestCx = -1;
            int bestCz = -1;
            for (int r = 1; r <= maxRadius; r++)
            {
                for (int dz = -r; dz <= r; dz++)
                {
                    for (int dx = -r; dx <= r; dx++)
                    {
                        if (Math.Abs(dx) != r && Math.Abs(dz) != r) continue;
                        int nx = startCx + dx;
                        int nz = startCz + dz;
                        if (!IsCellWalkable(nx, nz)) continue;
                        int dSq = dx * dx + dz * dz;
                        if (dSq < bestDistSq)
                        {
                            bestDistSq = dSq;
                            bestCx = nx;
                            bestCz = nz;
                        }
                    }
                }
                if (bestCx != -1)
                {
                    outCx = bestCx;
                    outCz = bestCz;
                    return true;
                }
            }
            outCx = startCx;
            outCz = startCz;
            return false;
        }

        private void HeapPush(int cellIdx, float fVal)
        {
            int pos = _heapSize++;
            _heapIdx[pos] = cellIdx;
            _heapF[pos] = fVal;
            _heapPos[cellIdx] = pos;
            SiftUp(pos);
        }

        private int HeapPop()
        {
            int top = _heapIdx[0];
            _heapSize--;
            if (_heapSize > 0)
            {
                int lastCell = _heapIdx[_heapSize];
                float lastF = _heapF[_heapSize];
                _heapIdx[0] = lastCell;
                _heapF[0] = lastF;
                _heapPos[lastCell] = 0;
                SiftDown(0);
            }
            return top;
        }

        private void HeapUpdate(int cellIdx, float newF)
        {
            int pos = _heapPos[cellIdx];
            if (newF < _heapF[pos])
            {
                _heapF[pos] = newF;
                SiftUp(pos);
            }
        }

        private void SiftUp(int pos)
        {
            int cur = pos;
            int cell = _heapIdx[cur];
            float f = _heapF[cur];
            while (cur > 0)
            {
                int parentPos = (cur - 1) >> 1;
                float pF = _heapF[parentPos];
                if (f >= pF) break;
                int pCell = _heapIdx[parentPos];
                _heapIdx[cur] = pCell;
                _heapF[cur] = pF;
                _heapPos[pCell] = cur;
                cur = parentPos;
            }
            _heapIdx[cur] = cell;
            _heapF[cur] = f;
            _heapPos[cell] = cur;
        }

        private void SiftDown(int pos)
        {
            int cur = pos;
            int cell = _heapIdx[cur];
            float f = _heapF[cur];
            int half = _heapSize >> 1;
            while (cur < half)
            {
                int child = (cur << 1) + 1;
                float childF = _heapF[child];
                int right = child + 1;
                if (right < _heapSize && _heapF[right] < childF)
                {
                    child = right;
                    childF = _heapF[right];
                }
                if (f <= childF) break;
                int cCell = _heapIdx[child];
                _heapIdx[cur] = cCell;
                _heapF[cur] = childF;
                _heapPos[cCell] = cur;
                cur = child;
            }
            _heapIdx[cur] = cell;
            _heapF[cur] = f;
            _heapPos[cell] = cur;
        }

        private bool HasGridLineOfSight(int cx0, int cz0, int cx1, int cz1)
        {
            int x = cx0;
            int z = cz0;
            int dx = Math.Abs(cx1 - cx0);
            int dz = Math.Abs(cz1 - cz0);
            int sx = cx0 < cx1 ? 1 : -1;
            int sz = cz0 < cz1 ? 1 : -1;
            int err = dx - dz;

            while (true)
            {
                if (!IsCellWalkable(x, z)) return false;
                if (x == cx1 && z == cz1) break;
                int e2 = 2 * err;
                bool steppedX = false;
                bool steppedZ = false;
                if (e2 > -dz) { err -= dz; x += sx; steppedX = true; }
                if (e2 < dx) { err += dx; z += sz; steppedZ = true; }
                if (steppedX && steppedZ)
                {
                    if (!IsCellWalkable(x - sx, z) || !IsCellWalkable(x, z - sz))
                        return false;
                }
            }
            return true;
        }

        private static float Octile(int ax, int az, int bx, int bz)
        {
            int dx = Math.Abs(ax - bx);
            int dz = Math.Abs(az - bz);
            return dx + dz + OctileDiff * (dx < dz ? dx : dz);
        }

        /// <summary>
        /// Writes A* path into caller-supplied waypoints list (zero allocations!).
        /// </summary>
        public void FindPath(float startX, float startZ, float goalX, float goalZ, List<Vec2> outWaypoints, int maxExpansions = 8000)
        {
            outWaypoints.Clear();
            var rawStart = _map.WorldToCell(startX, startZ);
            var rawGoal = _map.WorldToCell(goalX, goalZ);

            if (!TryFindNearestWalkableCell(rawStart.cx, rawStart.cz, out int sCx, out int sCz, 10) ||
                !TryFindNearestWalkableCellToward(rawGoal.cx, rawGoal.cz, sCx, sCz, out int gCx, out int gCz, 14))
            {
                outWaypoints.Add(new Vec2(goalX, goalZ));
                return;
            }

            bool rawGoalWalkable = IsWorldWalkable(goalX, goalZ);
            if (sCx == gCx && sCz == gCz)
            {
                outWaypoints.Add(rawGoalWalkable && HasWalkableLine(startX, startZ, goalX, goalZ)
                    ? new Vec2(goalX, goalZ)
                    : _map.CellToWorld(gCx, gCz));
                return;
            }

            if (HasGridLineOfSight(sCx, sCz, gCx, gCz))
            {
                var goalPt = rawGoalWalkable ? new Vec2(goalX, goalZ) : _map.CellToWorld(gCx, gCz);
                if (HasWalkableLine(startX, startZ, goalPt.X, goalPt.Z))
                {
                    outWaypoints.Add(goalPt);
                    return;
                }
            }

            _stampId++;
            if (_stampId >= 0xFFFFFFFEu)
            {
                Array.Clear(_openStamp, 0, _openStamp.Length);
                Array.Clear(_closedStamp, 0, _closedStamp.Length);
                _stampId = 1;
            }
            uint stamp = _stampId;
            _heapSize = 0;

            int gs = GridSize;
            int startIdx = sCz * gs + sCx;
            int goalIdx = gCz * gs + gCx;

            float hStart = Octile(sCx, sCz, gCx, gCz);
            _gScore[startIdx] = 0f;
            _parent[startIdx] = -1;
            _openStamp[startIdx] = stamp;
            HeapPush(startIdx, hStart);

            int expansions = 0;
            bool found = false;
            int bestClosestIdx = startIdx;
            float bestClosestH = hStart;

            while (_heapSize > 0 && expansions < maxExpansions)
            {
                int curIdx = HeapPop();
                if (curIdx == goalIdx) { found = true; break; }

                _closedStamp[curIdx] = stamp;
                expansions++;

                int cx = curIdx % gs;
                int cz = curIdx / gs;
                float curG = _gScore[curIdx];

                float hCur = Octile(cx, cz, gCx, gCz);
                if (hCur < bestClosestH)
                {
                    bestClosestH = hCur;
                    bestClosestIdx = curIdx;
                }

                for (int d = 0; d < 8; d++)
                {
                    int dx = DirX[d];
                    int dz = DirZ[d];
                    int nx = cx + dx;
                    int nz = cz + dz;
                    if (nx < 0 || nz < 0 || nx >= gs || nz >= gs) continue;
                    int nIdx = nz * gs + nx;
                    if (Grid[nIdx] != 0) continue;
                    if (_closedStamp[nIdx] == stamp) continue;

                    if (dx != 0 && dz != 0)
                    {
                        if (Grid[cz * gs + (cx + dx)] != 0 || Grid[(cz + dz) * gs + cx] != 0)
                            continue;
                    }

                    float tentativeG = curG + DirCost[d];
                    if (_openStamp[nIdx] != stamp)
                    {
                        _openStamp[nIdx] = stamp;
                        _gScore[nIdx] = tentativeG;
                        _parent[nIdx] = curIdx;
                        HeapPush(nIdx, tentativeG + Octile(nx, nz, gCx, gCz) * 1.06f);
                    }
                    else if (tentativeG < _gScore[nIdx])
                    {
                        _gScore[nIdx] = tentativeG;
                        _parent[nIdx] = curIdx;
                        HeapUpdate(nIdx, tentativeG + Octile(nx, nz, gCx, gCz) * 1.06f);
                    }
                }
            }

            int endIdx = found ? goalIdx : bestClosestIdx;
            _cellPathBuf.Clear();
            int trace = endIdx;
            while (trace != -1 && trace != startIdx)
            {
                _cellPathBuf.Add((trace % gs, trace / gs));
                trace = _parent[trace];
            }
            _cellPathBuf.Reverse();

            if (_cellPathBuf.Count == 0)
            {
                outWaypoints.Add(_map.CellToWorld(gCx, gCz));
                return;
            }

            // 1. Collinear waypoint pruning
            _prunedBuf.Clear();
            int prevDx = 999, prevDz = 999;
            (int cx, int cz) prevCell = (sCx, sCz);
            for (int i = 0; i < _cellPathBuf.Count; i++)
            {
                var c = _cellPathBuf[i];
                int dx = c.cx - prevCell.cx;
                int dz = c.cz - prevCell.cz;
                if (dx == prevDx && dz == prevDz && _prunedBuf.Count > 0)
                    _prunedBuf[_prunedBuf.Count - 1] = c;
                else
                {
                    _prunedBuf.Add(c);
                    prevDx = dx;
                    prevDz = dz;
                }
                prevCell = c;
            }

            // 2. LOS string pulling
            (int cx, int cz) anchor = (sCx, sCz);
            int idx = 0;
            while (idx < _prunedBuf.Count)
            {
                int furthest = idx;
                int maxLook = Math.Min(_prunedBuf.Count - 1, idx + 28);
                for (int j = maxLook; j > idx; j--)
                {
                    if (HasGridLineOfSight(anchor.cx, anchor.cz, _prunedBuf[j].cx, _prunedBuf[j].cz))
                    {
                        furthest = j;
                        break;
                    }
                }
                var nextPt = _prunedBuf[furthest];
                outWaypoints.Add(_map.CellToWorld(nextPt.cx, nextPt.cz));
                anchor = nextPt;
                idx = furthest + 1;
            }

            if (found && IsWorldWalkable(goalX, goalZ) && outWaypoints.Count > 0)
                outWaypoints[outWaypoints.Count - 1] = new Vec2(goalX, goalZ);
        }
    }
}
