-- ============================================================
-- Testbench MATRICAGE (auto-verifiant)
--   - 5000 pixels aleatoires + cas limites
--   - Y, R-Y, B-Y compares au modele entier exact
--   - Y compare a la formule reelle (ecart <= 1)
--   - latence de 3 clk et alignement des synchros
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity TB_MATRICAGE is
end entity TB_MATRICAGE;

architecture Simulation of TB_MATRICAGE is

    constant CLK_PERIOD : time := 37 ns;
    constant N          : natural := 5000;
    constant LAT        : natural := 3;

    signal clk     : STD_LOGIC := '0';
    signal reset   : STD_LOGIC := '1';
    signal fin     : boolean := false;

    signal r, g, b : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal de, hs, vs : STD_LOGIC := '0';
    signal y       : STD_LOGIC_VECTOR(7 downto 0);
    signal ry, by  : STD_LOGIC_VECTOR(8 downto 0);
    signal de_o, hs_o, vs_o : STD_LOGIC;

    type t_vec is array (0 to N-1) of integer;

begin

    clk <= not clk after CLK_PERIOD / 2 when not fin else '0';

    DUT : entity work.MATRICAGE
        generic map ( W => 8 )
        port map (
            clk => clk, reset => reset,
            r_in => r, g_in => g, b_in => b,
            de_in => de, hs_in => hs, vs_in => vs,
            y_out => y, ry_out => ry, by_out => by,
            de_out => de_o, hs_out => hs_o, vs_out => vs_o
        );

    process
        variable vr, vg, vb, vsy : t_vec;
        variable s1, s2   : positive := 42;
        variable rnd      : real;
        variable yi, ye   : integer;
        variable yr       : real;
        variable errors   : natural := 0;
        variable j        : integer;
    begin
        -- generation des vecteurs : cas limites puis aleatoire
        vr(0) := 0;   vg(0) := 0;   vb(0) := 0;
        vr(1) := 255; vg(1) := 255; vb(1) := 255;
        vr(2) := 255; vg(2) := 0;   vb(2) := 0;
        vr(3) := 0;   vg(3) := 255; vb(3) := 0;
        vr(4) := 0;   vg(4) := 0;   vb(4) := 255;
        vr(5) := 128; vg(5) := 128; vb(5) := 128;
        for i in 6 to N-1 loop
            uniform(s1, s2, rnd); vr(i) := integer(trunc(rnd * 256.0));
            uniform(s1, s2, rnd); vg(i) := integer(trunc(rnd * 256.0));
            uniform(s1, s2, rnd); vb(i) := integer(trunc(rnd * 256.0));
        end loop;
        for i in 0 to N-1 loop
            vsy(i) := i mod 8;              -- motif de synchros (3 bits)
        end loop;

        wait for 3 * CLK_PERIOD;
        wait until falling_edge(clk);
        reset <= '0';

        for i in 0 to N + LAT - 1 loop
            wait until falling_edge(clk);
            -- appliquer le vecteur i
            if i < N then
                r  <= std_logic_vector(to_unsigned(vr(i), 8));
                g  <= std_logic_vector(to_unsigned(vg(i), 8));
                b  <= std_logic_vector(to_unsigned(vb(i), 8));
                de <= to_unsigned(vsy(i), 3)(0);
                hs <= to_unsigned(vsy(i), 3)(1);
                vs <= to_unsigned(vsy(i), 3)(2);
            end if;
            -- verifier la sortie du vecteur i - LAT
            j := i - LAT;
            if j >= 0 then
                ye := (77 * vr(j) + 150 * vg(j) + 29 * vb(j) + 128) / 256;
                yi := to_integer(unsigned(y));
                yr := 0.299 * real(vr(j)) + 0.587 * real(vg(j)) + 0.114 * real(vb(j));
                if yi /= ye then
                    errors := errors + 1;
                    report "Y faux, vecteur " & integer'image(j) & " : " &
                           integer'image(yi) & " attendu " & integer'image(ye) severity error;
                end if;
                if abs(real(yi) - yr) > 1.0 then
                    errors := errors + 1;
                    report "Y trop loin de la formule reelle, vecteur " & integer'image(j) severity error;
                end if;
                if to_integer(signed(ry)) /= vr(j) - ye then
                    errors := errors + 1;
                    report "R-Y faux, vecteur " & integer'image(j) severity error;
                end if;
                if to_integer(signed(by)) /= vb(j) - ye then
                    errors := errors + 1;
                    report "B-Y faux, vecteur " & integer'image(j) severity error;
                end if;
                if de_o /= to_unsigned(vsy(j), 3)(0) or hs_o /= to_unsigned(vsy(j), 3)(1)
                   or vs_o /= to_unsigned(vsy(j), 3)(2) then
                    errors := errors + 1;
                    report "Synchros desalignees, vecteur " & integer'image(j) severity error;
                end if;
            end if;
        end loop;

        if errors = 0 then
            report "TB_MATRICAGE : SUCCES (" & integer'image(N) & " pixels verifies)" severity note;
        else
            report "TB_MATRICAGE : ECHEC, " & integer'image(errors) & " erreurs" severity error;
        end if;
        fin <= true;
        wait;
    end process;

end architecture Simulation;
