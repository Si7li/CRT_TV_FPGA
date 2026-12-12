-- ============================================================
-- Testbench TOP_NEXYS3 (auto-verifiant), DCM remplace par un
-- diviseur par 4 (USE_DCM = false), anti-rebond raccourci.
--
--   1. apres 2 trames : sync_ok (LED5) et PLL verrouillee (LED6),
--      pas de couleur (LED7) car SW2 = 0
--   2. SW2 = 1 -> LED7 (burst vu)
--   3. SW0 = 1 -> sortie VGA en gris (R = V, B = poids forts de R)
--   4. sur toute la simulation : aucune LED de defaut (LED0..4)
--      ne s'allume, la synchro interne etant parfaite
--   5. SW3 = 1 : la photo s'affiche pixel pour pixel comme dans
--      image_rom.txt (position retrouvee a partir de Hsync/Vsync),
--      bandes noires sur les cotes
--   6. SW3 = 1 et SW0 = 1 : photo en gris
--   7. SW4 = 1 : contours de la photo (gris, pas tout noirs)
--   8. SW5 = 1 : contours en tout ou rien (blanc ou noir seulement)
--   9. seuil : 128 au depart, BTNU +8, BTNL -1, BTNR +1, BTND maintenu
--      (repetition) ; valeur envoyee a l'afficheur en decimal
--  10. SW6 = 1 : photo inversee, pixel pour pixel
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
library modelsim_lib;
use modelsim_lib.util.all;      -- init_signal_spy (horloge pixel interne)

entity TB_TOP_NEXYS3 is
end entity TB_TOP_NEXYS3;

architecture Simulation of TB_TOP_NEXYS3 is

    constant CLK_PERIOD : time := 10 ns;            -- 100 MHz
    constant LIGNE      : time := 32 us;            -- 800 pixels a 25 MHz
    constant TRAME      : time := 525 * LIGNE;      -- 16.8 ms

    signal clk  : STD_LOGIC := '0';
    signal fin  : boolean := false;
    signal sw   : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');
    signal btns : STD_LOGIC := '0';
    signal btnu, btnd, btnl, btnr : STD_LOGIC := '0';
    signal seuil_spy : unsigned(7 downto 0);              -- DUT/seuil
    signal aff_spy   : STD_LOGIC_VECTOR(15 downto 0);     -- DUT/aff_val
    signal inverse   : boolean := false;                  -- photo attendue en negatif
    signal led  : STD_LOGIC_VECTOR(7 downto 0);
    signal seg  : STD_LOGIC_VECTOR(6 downto 0);
    signal dp   : STD_LOGIC;
    signal an   : STD_LOGIC_VECTOR(3 downto 0);
    signal vr, vg : STD_LOGIC_VECTOR(2 downto 0);
    signal vb   : STD_LOGIC_VECTOR(2 downto 1);
    signal hs, vs : STD_LOGIC;
    signal ja_o : STD_LOGIC_VECTOR(4 downto 0);

    signal vu   : STD_LOGIC_VECTOR(4 downto 0) := (others => '0');  -- LED de defaut vue
    signal pas_gris : natural := 0;                 -- pixels non gris en mode N/B
    signal pixels   : natural := 0;
    signal compte_gris : boolean := false;
    signal pas_bin     : natural := 0;          -- pixels ni noirs ni blancs

    -- verification de la photo
    type t_rom is array (0 to 65535) of bit_vector(7 downto 0);
    impure function charge_rom (nom : string) return t_rom is
        file f       : text open read_mode is nom;
        variable l   : line;
        variable rom : t_rom;
    begin
        for i in t_rom'range loop
            readline(f, l);
            read(l, rom(i));
        end loop;
        return rom;
    end function;
    constant FICHIER : string := "../fpga/src/image_rom.txt";
    constant ROM     : t_rom  := charge_rom(FICHIER);

    signal clk_pix     : STD_LOGIC := '0';
    signal verif_img   : boolean := false;
    signal img_ok, img_faux : natural := 0;

begin

    clk <= not clk after CLK_PERIOD / 2 when not fin else '0';

    DUT : entity work.TOP_NEXYS3
        generic map ( USE_DCM => false, N_STABLE => 4, LED_HOLD => 1000,
                      REP_DELAI => 200, REP_PER => 50, IMAGE => FICHIER )
        port map (
            clk => clk, sw => sw, btns => btns,
            btnu => btnu, btnd => btnd, btnl => btnl, btnr => btnr,
            led => led, seg => seg, dp => dp, an => an,
            vgaRed => vr, vgaGreen => vg, vgaBlue => vb, Hsync => hs, Vsync => vs,
            JA_out => ja_o, JA_in => '1'
        );

    -- espionne l'horloge pixel interne du DUT
    process
    begin
        init_signal_spy("/tb_top_nexys3/DUT/clk_pix", "/tb_top_nexys3/clk_pix", 0);
        init_signal_spy("/tb_top_nexys3/DUT/seuil",   "/tb_top_nexys3/seuil_spy", 0);
        init_signal_spy("/tb_top_nexys3/DUT/aff_val", "/tb_top_nexys3/aff_spy", 0);
        wait;
    end process;

    -- photo : position du pixel retrouvee depuis Hsync/Vsync
    --   front descendant de Hsync = pixel h 656 ; front de Vsync = ligne 490
    process (clk_pix)
        variable hs_p, vs_p : STD_LOGIC := '1';
        variable k, l       : integer := -1;   -- pixels depuis Hsync, lignes depuis Vsync
        variable h, v, a    : integer;
        variable code       : bit_vector(7 downto 0);
        variable att        : STD_LOGIC_VECTOR(7 downto 0);
    begin
        if rising_edge(clk_pix) then
            if vs = '0' and vs_p = '1' then
                l := -1;
            end if;
            if hs = '0' and hs_p = '1' then
                k := 0;
                if l >= -1 then l := l + 1; end if;
            elsif k >= 0 then
                k := k + 1;
            end if;
            hs_p := hs; vs_p := vs;

            if verif_img and k >= 0 and l >= 0 then
                if k >= 144 then
                    h := k - 144; v := (490 + l + 1) mod 525;
                else
                    h := 656 + k; v := (490 + l) mod 525;
                end if;
                if h < 640 and v < 480 then
                    if h >= 64 and h < 576 then
                        a := (v / 2) * 256 + (h - 64) / 2;
                        code := ROM(a);
                        att := to_stdlogicvector(code);
                    else
                        att := (others => '0');            -- bandes noires
                    end if;
                    if inverse then att := not att; end if;
                    if vr = att(7 downto 5) and vg = att(4 downto 2) and vb = att(1 downto 0) then
                        img_ok <= img_ok + 1;
                    else
                        img_faux <= img_faux + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    -- memorise les LEDs de defaut qui se sont allumees
    process (clk)
    begin
        if rising_edge(clk) then
            vu <= vu or led(4 downto 0);
        end if;
    end process;

    -- verifie que l'image est grise (R = V et B = 2 poids forts de R)
    process (clk)
    begin
        if rising_edge(clk) then
            if compte_gris and (vr /= "000" or vg /= "000" or vb /= "00") then
                pixels <= pixels + 1;
                if vr /= vg or vb /= vr(2 downto 1) then
                    pas_gris <= pas_gris + 1;
                end if;
                if vr /= "111" or vg /= "111" or vb /= "11" then
                    pas_bin <= pas_bin + 1;
                end if;
            end if;
        end if;
    end process;

    process
        variable errors : natural := 0;
        variable p0, n0, b0 : natural;
        variable s0 : integer;

        procedure appuie (signal b : out STD_LOGIC; duree : time) is
        begin
            b <= '1'; wait for duree; b <= '0'; wait for 2 us;
        end procedure;

        -- valeur decimale attendue sur l'afficheur (0 & centaines & dizaines & unites)
        function bcd (v : natural) return STD_LOGIC_VECTOR is
        begin
            return "0000" & std_logic_vector(to_unsigned(v / 100, 4))
                   & std_logic_vector(to_unsigned((v / 10) mod 10, 4))
                   & std_logic_vector(to_unsigned(v mod 10, 4));
        end function;

        procedure verifie_seuil (nom : string; attendu : natural) is
        begin
            if to_integer(seuil_spy) /= attendu or aff_spy /= bcd(attendu) then
                errors := errors + 1;
                report nom & " : seuil = " & integer'image(to_integer(seuil_spy))
                       & ", attendu " & integer'image(attendu) severity error;
            else
                report nom & " : seuil = " & integer'image(attendu) & " OK" severity note;
            end if;
        end procedure;
    begin
        -- reset general au demarrage
        btns <= '1';
        wait for 5 us;
        btns <= '0';

        -- 1. regime etabli
        wait for 2 * TRAME;
        if led(5) /= '1' then
            errors := errors + 1; report "1. sync_ok (LED5) eteinte" severity error;
        end if;
        if led(6) /= '1' then
            errors := errors + 1; report "1. PLL (LED6) non verrouillee" severity error;
        end if;
        if led(7) /= '0' then
            errors := errors + 1; report "1. LED7 allumee sans burst" severity error;
        end if;
        report "1. Regime etabli verifie" severity note;

        -- 2. burst
        sw(2) <= '1';
        wait for 20 * LIGNE;
        if led(7) /= '1' then
            errors := errors + 1; report "2. LED7 eteinte avec burst" severity error;
        else
            report "2. Burst detecte (LED7) OK" severity note;
        end if;

        -- 3. noir et blanc
        sw(0) <= '1';
        wait for 2 * LIGNE;
        compte_gris <= true;
        wait for 100 * LIGNE;
        compte_gris <= false;
        if pas_gris /= 0 or pixels = 0 then
            errors := errors + 1;
            report "3. image N/B : " & integer'image(pas_gris) & " pixels non gris sur "
                   & integer'image(pixels) severity error;
        else
            report "3. Image N/B OK (" & integer'image(pixels) & " pixels gris)" severity note;
        end if;

        -- 4. une trame de plus, puis bilan des LEDs de defaut
        wait for TRAME;
        if vu /= "00000" then
            errors := errors + 1;
            report "4. LED de defaut allumee alors que la synchro est propre" severity error;
        elsif led(5) /= '1' or led(6) /= '1' then
            errors := errors + 1;
            report "4. LED5 ou LED6 eteinte en fin de simulation" severity error;
        else
            report "4. Aucune fausse alarme sur toute la simulation" severity note;
        end if;

        -- 5. photo, pixel pour pixel
        sw(0) <= '0';
        sw(3) <= '1';
        wait for 4 * LIGNE;
        verif_img <= true;
        wait for TRAME + 2 * LIGNE;
        verif_img <= false;
        if img_faux /= 0 or img_ok < 640 * 480 then
            errors := errors + 1;
            report "5. photo : " & integer'image(img_faux) & " pixels faux, "
                   & integer'image(img_ok) & " justes" severity error;
        else
            report "5. Photo OK (" & integer'image(img_ok) & " pixels conformes au fichier)" severity note;
        end if;

        -- 6. photo en noir et blanc
        sw(0) <= '1';
        wait for 2 * LIGNE;
        p0 := pas_gris; n0 := pixels;
        compte_gris <= true;
        wait for 100 * LIGNE;
        compte_gris <= false;
        if pas_gris /= p0 or pixels = n0 then
            errors := errors + 1;
            report "6. photo N/B : " & integer'image(pas_gris - p0) & " pixels non gris" severity error;
        else
            report "6. Photo N/B OK (" & integer'image(pixels - n0) & " pixels gris)" severity note;
        end if;

        -- 7. contours de la photo (niveaux de gris)
        sw(0) <= '0';
        sw(4) <= '1';
        wait for 4 * LIGNE;
        p0 := pas_gris; n0 := pixels; b0 := pas_bin;
        compte_gris <= true;
        wait for 100 * LIGNE;
        compte_gris <= false;
        if pas_gris /= p0 or pixels - n0 < 1000 or pas_bin = b0 then
            errors := errors + 1;
            report "7. contours : " & integer'image(pixels - n0) & " pixels non noirs, "
                   & integer'image(pas_gris - p0) & " non gris" severity error;
        else
            report "7. Contours OK (" & integer'image(pixels - n0)
                   & " pixels de contour, en niveaux de gris)" severity note;
        end if;

        -- 8. contours tout ou rien
        sw(5) <= '1';
        wait for 4 * LIGNE;
        n0 := pixels; b0 := pas_bin;
        compte_gris <= true;
        wait for 100 * LIGNE;
        compte_gris <= false;
        if pas_bin /= b0 or pixels - n0 < 100 then
            errors := errors + 1;
            report "8. bords : " & integer'image(pas_bin - b0) & " pixels ni noirs ni blancs" severity error;
        else
            report "8. Bords OK (" & integer'image(pixels - n0) & " pixels blancs, le reste noir)" severity note;
        end if;

        -- 9. reglage du seuil (SW4 = 1 : l'afficheur montre le seuil)
        verifie_seuil("9. depart", 128);
        appuie(btnu, 2 us);  verifie_seuil("9. BTNU (+8)", 136);
        appuie(btnl, 2 us);  verifie_seuil("9. BTNL (-1)", 135);
        appuie(btnr, 2 us);  verifie_seuil("9. BTNR (+1)", 136);
        appuie(btnd, 20 us);                    -- maintenu : repetition
        s0 := 136 - to_integer(seuil_spy);
        if s0 < 24 or s0 mod 8 /= 0 then
            errors := errors + 1;
            report "9. BTND maintenu : seuil a baisse de " & integer'image(s0) severity error;
        else
            verifie_seuil("9. BTND maintenu (-" & integer'image(s0) & ")", 136 - s0);
        end if;

        -- 10. photo inversee
        sw(4) <= '0'; sw(5) <= '0'; sw(6) <= '1';
        inverse <= true;
        wait for 4 * LIGNE;
        n0 := img_ok; b0 := img_faux;
        verif_img <= true;
        wait for TRAME + 2 * LIGNE;
        verif_img <= false;
        if img_faux /= b0 or img_ok - n0 < 640 * 480 then
            errors := errors + 1;
            report "10. photo inversee : " & integer'image(img_faux - b0) & " pixels faux" severity error;
        else
            report "10. Inversion OK (" & integer'image(img_ok - n0) & " pixels en negatif)" severity note;
        end if;

        if errors = 0 then
            report "TB_TOP_NEXYS3 : SUCCES" severity note;
        else
            report "TB_TOP_NEXYS3 : ECHEC, " & integer'image(errors) & " erreurs" severity error;
        end if;
        fin <= true;
        wait;
    end process;

end architecture Simulation;
