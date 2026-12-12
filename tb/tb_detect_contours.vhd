-- ============================================================
-- Testbench DETECT_CONTOURS (auto-verifiant)
--
-- Petit format video : 24 pixels actifs + 8 de suppression par
-- ligne, 12 lignes actives + 3 lignes de suppression (vsync sur
-- la 2e). 3 images : aleatoire (seuil 128), barres verticales
-- (seuil 0), aleatoire (seuil 40).
--
-- Chaque pixel de sortie (contour et bord) est compare a un
-- modele de reference (flou 3x3 puis Sobel, calcule ici), ainsi
-- que l'alignement des synchros (latence 5 clk).
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity TB_DETECT_CONTOURS is
end entity TB_DETECT_CONTOURS;

architecture Simulation of TB_DETECT_CONTOURS is

    constant CLK_PERIOD : time := 40 ns;
    constant LARG  : natural := 24;         -- pixels actifs
    constant TOTL  : natural := 32;         -- pixels par ligne
    constant HAUT  : natural := 12;         -- lignes actives
    constant NB_IM : natural := 3;
    constant CYC_IM: natural := (3 + HAUT) * TOTL;
    constant NCYC  : natural := NB_IM * CYC_IM;
    constant LAT   : natural := 5;
    type t_seuils is array (0 to 2) of natural;
    constant SEUILS : t_seuils := (128, 0, 40);

    signal clk  : STD_LOGIC := '0';
    signal fin  : boolean := false;
    signal reset: STD_LOGIC := '1';
    signal y_in : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal seuil : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal de, hs, vs : STD_LOGIC := '0';
    signal cont, bord : STD_LOGIC_VECTOR(7 downto 0);
    signal de_o, hs_o, vs_o : STD_LOGIC;

    type t_int  is array (0 to NCYC-1) of integer;
    type t_sl   is array (0 to NCYC-1) of STD_LOGIC;
    type t_img  is array (0 to HAUT-1, 0 to LARG-1) of integer;

begin

    clk <= not clk after CLK_PERIOD / 2 when not fin else '0';

    DUT : entity work.DETECT_CONTOURS
        generic map ( W => 8, LARG_MAX => LARG, VS_ACTIF => '0' )
        port map (
            clk => clk, reset => reset, y_in => y_in, seuil => seuil, de => de, hs => hs, vs => vs,
            contour => cont, bord => bord, de_o => de_o, hs_o => hs_o, vs_o => vs_o
        );

    process
        variable s_y, e_c, e_b : t_int;
        variable s_de, s_hs, s_vs : t_sl;
        variable s_s : t_int;                   -- seuil applique a chaque cycle
        variable im, bl : t_img;
        variable s1, s2 : positive := 5;
        variable rnd    : real;
        variable c, gx, gy, m : integer;
        variable errors : natural := 0;
        variable n_cont, n_bord : natural := 0;
        variable j : integer;
    begin
        -- ---------- construction des stimuli et des sorties attendues ----------
        for f in 0 to NB_IM - 1 loop
            for l in 0 to HAUT - 1 loop
                for x in 0 to LARG - 1 loop
                    if f = 1 then
                        if (x / 6) mod 2 = 0 then im(l, x) := 30; else im(l, x) := 220; end if;
                    else
                        uniform(s1, s2, rnd); im(l, x) := integer(trunc(rnd * 256.0));
                    end if;
                end loop;
            end loop;
            -- image floue de reference : bl(j, i) = flou centre en (i-1, j-1)
            for jj in 2 to HAUT - 1 loop
                for ii in 2 to LARG - 1 loop
                    bl(jj, ii) := (   im(jj-2,ii-2) + 2*im(jj-2,ii-1) +   im(jj-2,ii)
                                  + 2*im(jj-1,ii-2) + 4*im(jj-1,ii-1) + 2*im(jj-1,ii)
                                  +   im(jj,  ii-2) + 2*im(jj,  ii-1) +   im(jj,  ii) ) / 16;
                end loop;
            end loop;

            for k in 0 to CYC_IM - 1 loop
                c := f * CYC_IM + k;
                s_y(c) := 0; e_c(c) := 0; e_b(c) := 0; s_s(c) := SEUILS(f);
                s_de(c) := '0'; s_hs(c) := '1'; s_vs(c) := '1';
                if k mod TOTL >= 26 and k mod TOTL < 30 then s_hs(c) := '0'; end if;
                if k / TOTL < 3 then                            -- suppression trame
                    if k / TOTL = 1 then s_vs(c) := '0'; end if;
                else
                    j := k / TOTL - 3;                          -- ligne active
                    if k mod TOTL < LARG then
                        s_de(c) := '1';
                        s_y(c)  := im(j, k mod TOTL);
                        if k mod TOTL >= 4 and j >= 4 then
                            m := k mod TOTL;
                            gx := (bl(j-2,m) + 2*bl(j-1,m) + bl(j,m))
                                - (bl(j-2,m-2) + 2*bl(j-1,m-2) + bl(j,m-2));
                            gy := (bl(j,m-2) + 2*bl(j,m-1) + bl(j,m))
                                - (bl(j-2,m-2) + 2*bl(j-2,m-1) + bl(j-2,m));
                            m := abs(gx) + abs(gy);
                            if m > SEUILS(f) then
                                if m > 255 then e_c(c) := 255; else e_c(c) := m; end if;
                                e_b(c) := 255;
                            end if;
                        end if;
                    end if;
                end if;
            end loop;
        end loop;

        -- ---------- simulation ----------
        wait for 3 * CLK_PERIOD;
        wait until falling_edge(clk);
        reset <= '0';

        for i in 0 to NCYC + LAT - 1 loop
            wait until falling_edge(clk);
            if i < NCYC then
                y_in <= std_logic_vector(to_unsigned(s_y(i), 8));
                seuil <= std_logic_vector(to_unsigned(s_s(i), 8));
                de <= s_de(i); hs <= s_hs(i); vs <= s_vs(i);
            else
                de <= '0'; hs <= '1'; vs <= '1';
            end if;
            j := i - LAT;
            if j >= 0 then
                if de_o /= s_de(j) or hs_o /= s_hs(j) or vs_o /= s_vs(j) then
                    errors := errors + 1;
                    report "Synchros desalignees au cycle " & integer'image(j) severity error;
                end if;
                if to_integer(unsigned(cont)) /= e_c(j) or to_integer(unsigned(bord)) /= e_b(j) then
                    errors := errors + 1;
                    if errors <= 10 then
                        report "Cycle " & integer'image(j) & " : contour="
                               & integer'image(to_integer(unsigned(cont))) & " attendu "
                               & integer'image(e_c(j)) & ", bord="
                               & integer'image(to_integer(unsigned(bord))) & " attendu "
                               & integer'image(e_b(j)) severity error;
                    end if;
                end if;
                if e_c(j) > 0 then n_cont := n_cont + 1; end if;
                if e_b(j) > 0 then n_bord := n_bord + 1; end if;
            end if;
        end loop;

        if n_cont = 0 or n_bord = 0 then
            errors := errors + 1;
            report "Test trop faible : aucun contour attendu" severity error;
        end if;
        if errors = 0 then
            report "TB_DETECT_CONTOURS : SUCCES (" & integer'image(NCYC) & " cycles, "
                   & integer'image(n_cont) & " pixels de contour, "
                   & integer'image(n_bord) & " pixels de bord)" severity note;
        else
            report "TB_DETECT_CONTOURS : ECHEC, " & integer'image(errors) & " erreurs" severity error;
        end if;
        fin <= true;
        wait;
    end process;

end architecture Simulation;
