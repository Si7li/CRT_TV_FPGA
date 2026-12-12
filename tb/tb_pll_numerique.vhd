-- ============================================================
-- Testbench PLL_NUM a XOR + VCO (auto-verifiant)
--
-- Horloge 37 ns (27.03 MHz, donc deja decalee de +0.1 % par
-- rapport aux 27 MHz nominaux de la PLL).
-- Reference = impulsions de synchro ligne de 4.7 us.
--
-- On mesure le vrai decalage temporel entre chaque synchro et
-- le tick regenere (positif = tick en retard).
--
--   Phase 1 : 15625 Hz (64 us)           -> verrouillage
--   Phase 2 : saut a 15700 Hz (+0.5 %)   -> re-verrouillage
--   Phase 3 : gigue +/- 100 ns           -> reste verrouillee
--   Phase 4 : 10 impulsions manquantes   -> le volant continue
--             (10 ticks pendant le trou) et reste en phase
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity TB_PLL_NUM is
end entity TB_PLL_NUM;

architecture Simulation of TB_PLL_NUM is

    constant CLK_PERIOD : time := 37 ns;
    constant ACC_W      : positive := 24;
    constant OFS_MAX    : time := 300 ns;   -- decalage admis une fois verrouillee

    signal clk       : STD_LOGIC := '0';
    signal reset     : STD_LOGIC := '1';
    signal fin       : boolean := false;
    signal ref       : STD_LOGIC := '0';
    signal tick      : STD_LOGIC;
    signal phase     : STD_LOGIC_VECTOR(ACC_W-1 downto 0);
    signal perr      : STD_LOGIC_VECTOR(ACC_W-1 downto 0);
    signal locked    : STD_LOGIC;
    signal ref_sq, vco_out, xor_out : STD_LOGIC;
    signal sortie : STD_LOGIC;          -- pll_out : en phase avec l'entree

    signal tick_cnt  : natural := 0;
    signal ofs       : time := 0 ns;        -- dernier decalage synchro / tick
    signal ofs_s     : time := 0 ns;        -- dernier decalage entree / sortie (fronts montants)

begin

    clk <= not clk after CLK_PERIOD / 2 when not fin else '0';


    DUT : entity work.PLL_NUM
        generic map ( CLK_HZ => 27_000_000, REF_HZ => 15_625, ACC_W => ACC_W )
        port map (
            clk => clk, reset => reset, ref_in => ref,
            pll_out => sortie, pll_tick => tick, pll_phase => phase, phase_err => perr, locked => locked,
            ref_sq => ref_sq, vco_out => vco_out, xor_out => xor_out
        );

    -- compteur de ticks
    process (clk)
    begin
        if rising_edge(clk) then
            if tick = '1' then
                tick_cnt <= tick_cnt + 1;
            end if;
        end if;
    end process;

    -- mesure du decalage : le 2e evenement d'une paire proche donne l'ecart
    process
        variable t_ref, t_tick : time := -1 ms;
    begin
        wait until rising_edge(ref) or rising_edge(tick);
        if ref'event then
            t_ref := now;
            if now - t_tick < 10 us then ofs <= -(now - t_tick); end if;
        else
            t_tick := now;
            if now - t_ref < 10 us then ofs <= now - t_ref; end if;
        end if;
    end process;

    -- entree / sortie : ecart entre le front montant de ref et celui de pll_out
    process
        variable t_ref, t_out : time := -1 ms;
    begin
        wait until rising_edge(ref) or rising_edge(sortie);
        if ref'event then
            t_ref := now;
            if now - t_out < 10 us then ofs_s <= -(now - t_out); end if;
        else
            t_out := now;
            if now - t_ref < 10 us then ofs_s <= now - t_ref; end if;
        end if;
    end process;

    process
        variable errors : natural := 0;
        variable s1, s2 : positive := 3;
        variable rnd    : real;
        variable jit    : time;
        variable t0     : natural;
        variable max_o  : time;
        variable max_s  : time;
        variable t_lock : integer;

        -- une periode de reference (impulsion 4.7 us puis repos)
        procedure ligne (periode : time; present : boolean; gigue : time) is
        begin
            if present then
                ref <= '1';
            end if;
            wait for 4.7 us;
            ref <= '0';
            wait for periode - 4.7 us + gigue;
        end procedure;

        procedure mesure is
        begin
            if abs(ofs) > max_o then max_o := abs(ofs); end if;
            if abs(ofs_s) > max_s then max_s := abs(ofs_s); end if;
        end procedure;

        procedure verifie (nom : string) is
        begin
            if locked /= '1' then
                errors := errors + 1;
                report nom & " : PLL non verrouillee" severity error;
            end if;
            if max_o > OFS_MAX then
                errors := errors + 1;
                report nom & " : decalage synchro / tick trop grand" severity error;
            end if;
            if max_s > OFS_MAX then
                errors := errors + 1;
                report nom & " : entree et sortie pas en phase" severity error;
            end if;
            report nom & " : decalage max synchro / tick = "
                   & integer'image(max_o / 1 ns) & " ns, entree / sortie = "
                   & integer'image(max_s / 1 ns) & " ns" severity note;
        end procedure;

    begin
        wait for 5 * CLK_PERIOD;
        reset <= '0';
        wait for 10 us;

        -- ---------- phase 1 : 15625 Hz ----------
        t_lock := -1;
        for k in 1 to 200 loop
            ligne(64 us, true, 0 ns);
            if locked = '1' and t_lock < 0 then t_lock := k; end if;
        end loop;
        report "Phase 1 : verrouillage apres " & integer'image(t_lock) & " lignes" severity note;
        max_o := 0 ns; max_s := 0 ns;
        for k in 1 to 50 loop
            ligne(64 us, true, 0 ns);
            mesure;
        end loop;
        verifie("Phase 1 (15625 Hz)");

        -- ---------- phase 2 : 15700 Hz ----------
        for k in 1 to 200 loop
            ligne(1 sec / 15700, true, 0 ns);
        end loop;
        max_o := 0 ns; max_s := 0 ns;
        for k in 1 to 50 loop
            ligne(1 sec / 15700, true, 0 ns);
            mesure;
        end loop;
        verifie("Phase 2 (15700 Hz)");

        -- ---------- phase 3 : gigue ----------
        for k in 1 to 100 loop
            ligne(64 us, true, 0 ns);
        end loop;
        max_o := 0 ns; max_s := 0 ns;
        for k in 1 to 100 loop
            uniform(s1, s2, rnd);
            jit := (rnd - 0.5) * 200 ns;
            ligne(64 us, true, jit);
            mesure;
        end loop;
        verifie("Phase 3 (gigue +/-100 ns)");

        -- ---------- phase 4 : impulsions manquantes ----------
        for k in 1 to 50 loop
            ligne(64 us, true, 0 ns);
        end loop;
        t0 := tick_cnt;
        for k in 1 to 10 loop
            ligne(64 us, false, 0 ns);
        end loop;
        if tick_cnt - t0 /= 10 then
            errors := errors + 1;
            report "Phase 4 : " & integer'image(tick_cnt - t0)
                   & " ticks pendant le trou, 10 attendus" severity error;
        end if;
        -- premieres impulsions apres le trou : la phase doit encore etre bonne
        max_o := 0 ns; max_s := 0 ns;
        for k in 1 to 3 loop
            ligne(64 us, true, 0 ns);
            mesure;
        end loop;
        verifie("Phase 4 (10 synchros manquantes)");

        if errors = 0 then
            report "TB_PLL_NUM : SUCCES" severity note;
        else
            report "TB_PLL_NUM : ECHEC, " & integer'image(errors) & " erreurs" severity error;
        end if;
        fin <= true;
        wait;
    end process;

end architecture Simulation;
