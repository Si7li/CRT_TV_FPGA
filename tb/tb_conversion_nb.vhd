-- ============================================================
-- Testbench CONVERSION_NB (auto-verifiant)
--   - pixels aleatoires, nb_en bascule tous les 50 pixels
--   - mode N/B  : R = G = B = Y attendu
--   - bypass    : sortie = entree retardee de 3 clk
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity TB_CONVERSION_NB is
end entity TB_CONVERSION_NB;

architecture Simulation of TB_CONVERSION_NB is

    constant CLK_PERIOD : time := 37 ns;
    constant N          : natural := 2000;
    constant LAT        : natural := 3;

    signal clk     : STD_LOGIC := '0';
    signal reset   : STD_LOGIC := '1';
    signal fin     : boolean := false;

    signal nb_en   : STD_LOGIC := '0';
    signal r, g, b : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal de, hs, vs : STD_LOGIC := '0';
    signal ro, go, bo : STD_LOGIC_VECTOR(7 downto 0);
    signal de_o, hs_o, vs_o : STD_LOGIC;

    type t_vec is array (0 to N-1) of integer;

begin

    clk <= not clk after CLK_PERIOD / 2 when not fin else '0';

    DUT : entity work.CONVERSION_NB
        generic map ( W => 8 )
        port map (
            clk => clk, reset => reset, nb_en => nb_en,
            r_in => r, g_in => g, b_in => b,
            de_in => de, hs_in => hs, vs_in => vs,
            r_out => ro, g_out => go, b_out => bo,
            de_out => de_o, hs_out => hs_o, vs_out => vs_o
        );

    process
        variable vr, vg, vb, vn : t_vec;
        variable s1, s2  : positive := 7;
        variable rnd     : real;
        variable ye      : integer;
        variable er, eg, eb : integer;
        variable errors  : natural := 0;
        variable n_nb, n_col : natural := 0;
        variable j       : integer;
    begin
        for i in 0 to N-1 loop
            uniform(s1, s2, rnd); vr(i) := integer(trunc(rnd * 256.0));
            uniform(s1, s2, rnd); vg(i) := integer(trunc(rnd * 256.0));
            uniform(s1, s2, rnd); vb(i) := integer(trunc(rnd * 256.0));
            vn(i) := (i / 50) mod 2;
        end loop;

        wait for 3 * CLK_PERIOD;
        wait until falling_edge(clk);
        reset <= '0';

        for i in 0 to N + LAT - 1 loop
            wait until falling_edge(clk);
            if i < N then
                r <= std_logic_vector(to_unsigned(vr(i), 8));
                g <= std_logic_vector(to_unsigned(vg(i), 8));
                b <= std_logic_vector(to_unsigned(vb(i), 8));
                if vn(i) = 1 then nb_en <= '1'; else nb_en <= '0'; end if;
                de <= '1';
            end if;
            j := i - LAT;
            if j >= 0 then
                if vn(j) = 1 then
                    ye := (77 * vr(j) + 150 * vg(j) + 29 * vb(j) + 128) / 256;
                    er := ye; eg := ye; eb := ye;
                    n_nb := n_nb + 1;
                else
                    er := vr(j); eg := vg(j); eb := vb(j);
                    n_col := n_col + 1;
                end if;
                if to_integer(unsigned(ro)) /= er or to_integer(unsigned(go)) /= eg
                   or to_integer(unsigned(bo)) /= eb then
                    errors := errors + 1;
                    report "Pixel faux, vecteur " & integer'image(j) severity error;
                end if;
                if de_o /= '1' then
                    errors := errors + 1;
                    report "de_out faux, vecteur " & integer'image(j) severity error;
                end if;
            end if;
        end loop;

        if errors = 0 then
            report "TB_CONVERSION_NB : SUCCES (" & integer'image(n_nb) & " pixels N/B, "
                   & integer'image(n_col) & " pixels couleur)" severity note;
        else
            report "TB_CONVERSION_NB : ECHEC, " & integer'image(errors) & " erreurs" severity error;
        end if;
        fin <= true;
        wait;
    end process;

end architecture Simulation;
