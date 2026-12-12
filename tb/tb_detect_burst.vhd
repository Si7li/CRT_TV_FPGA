-- ============================================================
-- Testbench DETECT_BURST (auto-verifiant)
--
-- Video composite PAL simulee, echantillonnee a 27 MHz (37 ns) :
--   synchro (niveau 16) 127 clk, palier 64, burst 4.43 MHz
--   d'amplitude +/-20 a partir de 151 clk pendant 61 clk,
--   puis image (rampe). Bruit +/-1 ajoute.
--
--   1. 10 lignes couleur          -> burst vu, color = '1' apres 4
--   2. 1 ligne sans burst au milieu -> color reste a '1' (filtre)
--   3. 10 lignes N/B, bruit +/-3  -> pas de burst, color = '0'
--   4. 5 lignes N/B avec un saut de niveau dans la fenetre
--                                 -> pas de faux burst
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity TB_DETECT_BURST is
end entity TB_DETECT_BURST;

architecture Simulation of TB_DETECT_BURST is

    constant CLK_PERIOD : time := 37 ns;
    constant F_SC       : real := 4.43361875e6;   -- sous-porteuse PAL
    constant T_CLK      : real := 37.0e-9;

    signal clk       : STD_LOGIC := '0';
    signal reset     : STD_LOGIC := '1';
    signal fin       : boolean := false;
    signal video     : STD_LOGIC_VECTOR(7 downto 0) := x"40";
    signal hsync     : STD_LOGIC := '1';
    signal line_done : STD_LOGIC;
    signal burst_l   : STD_LOGIC;
    signal amp       : STD_LOGIC_VECTOR(7 downto 0);
    signal color     : STD_LOGIC;

begin

    clk <= not clk after CLK_PERIOD / 2 when not fin else '0';

    DUT : entity work.DETECT_BURST
        port map (
            clk => clk, reset => reset, video_in => video, hsync => hsync,
            line_done => line_done, burst_line => burst_l, burst_amp => amp, color => color
        );

    process
        variable errors : natural := 0;
        variable s1, s2 : positive := 11;
        variable rnd    : real;
        variable t_abs  : real := 0.0;     -- temps absolu (phase continue)

        -- type de ligne : 0 = couleur, 1 = N/B, 2 = N/B avec saut de niveau
        procedure ligne (kind : natural; bruit : real) is
            variable v : real;
        begin
            for c in 0 to 1727 loop
                if c < 127 then
                    hsync <= '0'; v := 16.0;
                else
                    hsync <= '1'; v := 64.0;
                    if c >= 151 and c < 212 then
                        if kind = 0 then
                            v := 64.0 + 20.0 * sin(MATH_2_PI * F_SC * t_abs);
                        elsif kind = 2 and c >= 180 then
                            v := 100.0;
                        end if;
                    elsif c >= 280 and c < 1690 then
                        v := 70.0 + real((c - 280) mod 180);
                    end if;
                end if;
                uniform(s1, s2, rnd);
                v := v + (rnd - 0.5) * 2.0 * bruit;
                if v < 0.0 then v := 0.0; elsif v > 255.0 then v := 255.0; end if;
                video <= std_logic_vector(to_unsigned(integer(v), 8));
                wait until rising_edge(clk);
                t_abs := t_abs + T_CLK;
            end loop;
        end procedure;

        procedure verifie (nom : string; burst_attendu, color_attendu : STD_LOGIC) is
        begin
            if burst_l /= burst_attendu or color /= color_attendu then
                errors := errors + 1;
                report nom & " : burst_line=" & std_logic'image(burst_l)
                       & " color=" & std_logic'image(color)
                       & " amp=" & integer'image(to_integer(unsigned(amp))) severity error;
            end if;
        end procedure;

    begin
        for c in 1 to 5 loop wait until rising_edge(clk); end loop;
        reset <= '0';

        -- 1. lignes couleur
        for k in 1 to 10 loop
            ligne(0, 1.0);
            if k >= 4 then
                verifie("1. Couleur ligne " & integer'image(k), '1', '1');
            else
                verifie("1. Couleur ligne " & integer'image(k), '1', '0');
            end if;
        end loop;
        report "1. Couleur : amplitude burst mesuree = "
               & integer'image(to_integer(unsigned(amp))) severity note;

        -- 2. une ligne sans burst au milieu
        ligne(1, 1.0);
        verifie("2. Ligne sans burst isolee", '0', '1');
        ligne(0, 1.0);
        verifie("2. Retour couleur", '1', '1');

        -- 3. lignes N/B bruitees
        for k in 1 to 10 loop
            ligne(1, 3.0);
            if k >= 4 then
                verifie("3. N/B ligne " & integer'image(k), '0', '0');
            else
                verifie("3. N/B ligne " & integer'image(k), '0', '1');
            end if;
        end loop;

        -- 4. saut de niveau dans la fenetre (grosse amplitude, pas d'oscillation)
        for k in 1 to 5 loop
            ligne(2, 1.0);
            verifie("4. Saut de niveau ligne " & integer'image(k), '0', '0');
        end loop;

        if errors = 0 then
            report "TB_DETECT_BURST : SUCCES" severity note;
        else
            report "TB_DETECT_BURST : ECHEC, " & integer'image(errors) & " erreurs" severity error;
        end if;
        fin <= true;
        wait;
    end process;

end architecture Simulation;
