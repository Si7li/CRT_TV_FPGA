-- ============================================================
-- Testbench DETECT_SYNCHRO (auto-verifiant)
--
-- Generateur PAL simplifie (1728 clk/ligne, impulsion H de
-- 127 clk, trames de 312/313 lignes, vsync = 3 lignes),
-- synchros actives bas. Defauts injectes un par un :
--   1. trames propres          -> aucun defaut, sync_ok = '1'
--   2. ligne trop courte       -> h_period_err
--   3. impulsion H trop etroite-> h_width_err
--   4. impulsion H supprimee   -> h_missing
--   5. trame de 300 lignes     -> v_period_err
--   6. vsync supprime          -> v_missing
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity TB_DETECT_SYNCHRO is
end entity TB_DETECT_SYNCHRO;

architecture Simulation of TB_DETECT_SYNCHRO is

    constant CLK_PERIOD : time := 37 ns;

    signal clk    : STD_LOGIC := '0';
    signal reset  : STD_LOGIC := '1';
    signal fin    : boolean := false;
    signal hsync  : STD_LOGIC := '1';
    signal vsync  : STD_LOGIC := '1';

    signal e_hp, e_hw, e_hm, e_vp, e_vm, ok : STD_LOGIC;
    signal err_count : STD_LOGIC_VECTOR(15 downto 0);

    signal n_hp, n_hw, n_hm, n_vp, n_vm : natural := 0;
    signal clr : boolean := false;

begin

    clk <= not clk after CLK_PERIOD / 2 when not fin else '0';

    DUT : entity work.DETECT_SYNCHRO
        port map (
            clk => clk, reset => reset, hsync => hsync, vsync => vsync,
            h_period_err => e_hp, h_width_err => e_hw, h_missing => e_hm,
            v_period_err => e_vp, v_missing => e_vm,
            sync_ok => ok, err_count => err_count
        );

    -- comptage des impulsions de defaut
    process (clk)
    begin
        if rising_edge(clk) then
            if clr then
                n_hp <= 0; n_hw <= 0; n_hm <= 0; n_vp <= 0; n_vm <= 0;
            else
                if e_hp = '1' then n_hp <= n_hp + 1; end if;
                if e_hw = '1' then n_hw <= n_hw + 1; end if;
                if e_hm = '1' then n_hm <= n_hm + 1; end if;
                if e_vp = '1' then n_vp <= n_vp + 1; end if;
                if e_vm = '1' then n_vm <= n_vm + 1; end if;
            end if;
        end if;
    end process;

    process
        variable errors : natural := 0;

        -- une ligne : periode et largeur en clk, impulsion H presente ou non
        procedure ligne (periode, largeur : natural; h_ok, v_actif : boolean) is
        begin
            if v_actif then vsync <= '0'; else vsync <= '1'; end if;
            if h_ok then hsync <= '0'; end if;
            for c in 1 to largeur loop wait until rising_edge(clk); end loop;
            hsync <= '1';
            for c in largeur + 1 to periode loop wait until rising_edge(clk); end loop;
        end procedure;

        -- une trame ; fault_line >= 0 : ligne ou injecter le defaut
        -- defaut : 0 aucun, 1 ligne courte, 2 H etroite, 3 H absente, 4 pas de vsync
        procedure trame (nb_lignes : natural; defaut, fault_line : integer) is
            variable per, larg : natural;
            variable h_ok, v_on : boolean;
        begin
            for l in 0 to nb_lignes - 1 loop
                per := 1728; larg := 127; h_ok := true;
                v_on := l < 3 and defaut /= 4;
                if l = fault_line then
                    case defaut is
                        when 1 => per  := 1700;
                        when 2 => larg := 60;
                        when 3 => h_ok := false;
                        when others => null;
                    end case;
                end if;
                ligne(per, larg, h_ok, v_on);
            end loop;
        end procedure;

        procedure raz is
        begin
            clr <= true;
            wait until rising_edge(clk);
            clr <= false;
            wait until rising_edge(clk);
        end procedure;

        procedure attendu (nom : string; hp, hw, hm, vp, vm : boolean) is
        begin
            if (n_hp > 0) /= hp or (n_hw > 0) /= hw or (n_hm > 0) /= hm
               or (n_vp > 0) /= vp or (n_vm > 0) /= vm then
                errors := errors + 1;
                report nom & " : defauts inattendus  hp=" & integer'image(n_hp)
                       & " hw=" & integer'image(n_hw) & " hm=" & integer'image(n_hm)
                       & " vp=" & integer'image(n_vp) & " vm=" & integer'image(n_vm)
                       severity error;
            else
                report nom & " : OK" severity note;
            end if;
        end procedure;

    begin
        for c in 1 to 5 loop wait until rising_edge(clk); end loop;
        reset <= '0';

        -- 1. trames propres (alternance 312 / 313)
        trame(312, 0, -1); trame(313, 0, -1);
        raz;
        trame(312, 0, -1); trame(313, 0, -1); trame(312, 0, -1);
        attendu("1. Trames propres", false, false, false, false, false);
        if ok /= '1' then
            errors := errors + 1;
            report "1. sync_ok devrait valoir 1" severity error;
        end if;

        -- 2. ligne trop courte
        raz;
        trame(313, 1, 150);
        attendu("2. Ligne courte", true, false, false, false, false);
        if ok /= '1' then
            errors := errors + 1;
            report "2. sync_ok ne revient pas a 1" severity error;
        end if;

        -- 3. impulsion H trop etroite
        raz;
        trame(312, 2, 150);
        attendu("3. Impulsion H etroite", false, true, false, false, false);

        -- 4. impulsion H absente (la trame suivante compte aussi une ligne de
        --    moins : 313 -> 312 lignes vues, donc pas de defaut V)
        raz;
        trame(313, 3, 150);
        trame(312, 0, -1);
        attendu("4. Impulsion H absente", false, false, true, false, false);

        -- 5. trame trop courte
        raz;
        trame(300, 0, -1);
        trame(312, 0, -1);
        attendu("5. Trame de 300 lignes", false, false, false, true, false);

        -- 6. vsync absent pendant une trame
        raz;
        trame(313, 4, -1);
        trame(312, 0, -1);
        trame(313, 0, -1);
        attendu("6. Vsync absent", false, false, false, false, true);

        report "Compteur cumule de defauts : " & integer'image(to_integer(unsigned(err_count)))
               severity note;

        if errors = 0 then
            report "TB_DETECT_SYNCHRO : SUCCES" severity note;
        else
            report "TB_DETECT_SYNCHRO : ECHEC, " & integer'image(errors) & " erreurs" severity error;
        end if;
        fin <= true;
        wait;
    end process;

end architecture Simulation;
