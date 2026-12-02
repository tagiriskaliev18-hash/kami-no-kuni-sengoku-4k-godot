using System;
using System.Collections.Generic;

namespace KamisOfSengoku.Sim
{
    public sealed class FogOfWar
    {
        public readonly int GridSize;
        public readonly float CellSize;
        public readonly float HalfWorld;
        public int FogVersion { get; private set; }

        private int _localTeam;
        private readonly byte[][] _fogByTeam;
        private byte[][]? _savedFog;
        private bool _revealMap;
        private float _accumTime;
        private const float UpdateInterval = 0.25f;

        public FogOfWar(MapData map, bool revealMap = false, int localTeam = 0)
        {
            GridSize = map.GridSize;
            CellSize = map.CellSize;
            HalfWorld = map.WorldSize * 0.5f;
            _revealMap = revealMap;
            _localTeam = Math.Clamp(localTeam, 0, TeamConstants.TotalTeams - 1);

            int total = GridSize * GridSize;
            _fogByTeam = new byte[TeamConstants.TotalTeams][];
            for (int t = 0; t < TeamConstants.TotalTeams; t++)
                _fogByTeam[t] = new byte[total];

            if (_revealMap)
            {
                _savedFog = new byte[TeamConstants.TotalTeams][];
                for (int t = 0; t < TeamConstants.TotalTeams; t++)
                {
                    _savedFog[t] = (byte[])_fogByTeam[t].Clone();
                    Array.Fill(_fogByTeam[t], (byte)2);
                }
            }
        }

        public void SetLocalTeam(int team)
        {
            int clamped = Math.Clamp(team, 0, TeamConstants.TotalTeams - 1);
            if (_localTeam != clamped)
            {
                _localTeam = clamped;
                FogVersion++;
            }
        }

        public int LocalTeam => _localTeam;
        public bool IsRevealMap => _revealMap;

        public void SetRevealMap(bool reveal)
        {
            if (_revealMap == reveal) return;
            _revealMap = reveal;
            if (reveal)
            {
                _savedFog = new byte[TeamConstants.TotalTeams][];
                for (int t = 0; t < TeamConstants.TotalTeams; t++)
                {
                    _savedFog[t] = (byte[])_fogByTeam[t].Clone();
                    Array.Fill(_fogByTeam[t], (byte)2);
                }
            }
            else if (_savedFog != null)
            {
                for (int t = 0; t < TeamConstants.TotalTeams; t++)
                    Array.Copy(_savedFog[t], _fogByTeam[t], _fogByTeam[t].Length);
                _savedFog = null;
            }
            FogVersion++;
        }

        public byte[] GetTeamFog(int team)
        {
            if (team < 0 || team >= TeamConstants.TotalTeams) return _fogByTeam[0];
            return _fogByTeam[team];
        }

        public byte[] GetTeamFogCopy(int team)
        {
            var src = GetTeamFog(team);
            var copy = new byte[src.Length];
            Array.Copy(src, copy, src.Length);
            return copy;
        }

        public byte GetStateAt(int team, float x, float z)
        {
            if (_revealMap) return 2;
            int cx = Math.Clamp((int)MathF.Floor((x + HalfWorld) / CellSize), 0, GridSize - 1);
            int cz = Math.Clamp((int)MathF.Floor((z + HalfWorld) / CellSize), 0, GridSize - 1);
            return GetTeamFog(team)[cz * GridSize + cx];
        }

        public bool IsVisible(int team, float x, float z) => GetStateAt(team, x, z) == 2;
        public bool IsExplored(int team, float x, float z) => GetStateAt(team, x, z) >= 1;

        public void RevealAreaForTeam(int team, float x, float z, float radiusMeters)
        {
            if (team < 0 || team >= TeamConstants.TotalTeams) return;
            RevealCircle(_fogByTeam[team], x, z, radiusMeters, 1);
            FogVersion++;
        }

        public void Update(
            float dt,
            List<UnitEntity> units,
            List<BuildingEntity> buildings,
            bool force = false,
            List<SolarRevealBeacon>? solarReveals = null)
        {
            _accumTime += dt;
            if (!force && _accumTime < UpdateInterval) return;
            _accumTime = force ? 0f : _accumTime % UpdateInterval;

            if (_revealMap)
            {
                for (int t = 0; t < TeamConstants.TotalTeams; t++)
                    Array.Fill(_fogByTeam[t], (byte)2);
                FogVersion++;
                return;
            }

            // Demote visible (2) -> explored (1) for playable teams 0..4
            for (int t = 0; t <= 4; t++)
            {
                var grid = _fogByTeam[t];
                for (int i = 0; i < grid.Length; i++)
                {
                    if (grid[i] == 2) grid[i] = 1;
                }
            }

            for (int i = 0; i < units.Count; i++)
            {
                var u = units[i];
                if (u.Hp <= 0f || u.GarrisonedInId >= 0 || u.Team < 0 || u.Team > 4) continue;
                float los = GameData.GetUnit(u.Kind).Los;
                RevealCircle(_fogByTeam[u.Team], u.X, u.Z, los, 2);
            }

            for (int i = 0; i < buildings.Count; i++)
            {
                var b = buildings[i];
                if (b.Hp <= 0f || b.Team < 0 || b.Team > 4) continue;
                float los = GameData.GetBuilding(b.Kind).Los;
                RevealCircle(_fogByTeam[b.Team], b.X, b.Z, b.IsConstructed ? los : MathF.Max(8f, los * 0.6f), 2);
            }

            if (solarReveals != null)
            {
                for (int i = 0; i < solarReveals.Count; i++)
                {
                    var beacon = solarReveals[i];
                    if (beacon.TimeRemaining <= 0f || beacon.Team < 0 || beacon.Team > 4) continue;
                    RevealCircle(_fogByTeam[beacon.Team], beacon.X, beacon.Z, beacon.Radius, 2);
                }
            }

            FogVersion++;
        }

        private void RevealCircle(byte[] grid, float worldX, float worldZ, float radiusMeters, byte stateVal)
        {
            int rCells = (int)MathF.Ceiling(radiusMeters / CellSize);
            int centerCx = (int)MathF.Floor((worldX + HalfWorld) / CellSize);
            int centerCz = (int)MathF.Floor((worldZ + HalfWorld) / CellSize);
            float rSq = radiusMeters * radiusMeters;

            int minCx = Math.Max(0, centerCx - rCells);
            int maxCx = Math.Min(GridSize - 1, centerCx + rCells);
            int minCz = Math.Max(0, centerCz - rCells);
            int maxCz = Math.Min(GridSize - 1, centerCz + rCells);

            for (int cz = minCz; cz <= maxCz; cz++)
            {
                float wz = -HalfWorld + (cz + 0.5f) * CellSize;
                float dz = wz - worldZ;
                float dzSq = dz * dz;
                int row = cz * GridSize;
                for (int cx = minCx; cx <= maxCx; cx++)
                {
                    float wx = -HalfWorld + (cx + 0.5f) * CellSize;
                    float dx = wx - worldX;
                    if (dx * dx + dzSq <= rSq)
                    {
                        int idx = row + cx;
                        if (grid[idx] < stateVal)
                            grid[idx] = stateVal;
                    }
                }
            }
        }
    }
}
