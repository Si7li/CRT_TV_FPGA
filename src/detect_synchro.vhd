-- ============================================================
-- DETECTION DE DEFAUTS DE SYNCHRO
--
-- Surveille hsync et vsync (synchros separees, comme en VGA
-- ou en sortie d'un separateur de synchro type LM1881).
--
-- Defauts detectes (impulsion de 1 clk sur la sortie) :
--   h_period_err : periode ligne hors [H_PERIOD +/- H_TOL]
--   h_width_err  : largeur impulsion H hors [H_WIDTH +/- H_WTOL]
--   h_missing    : aucune impulsion H depuis H_PERIOD + H_TOL
--   v_period_err : nb de lignes par trame hors [V_LINES_MIN, V_LINES_MAX]
--   v_missing    : aucune impulsion V depuis V_LINES_MAX + V_MISS_MARGIN
--                  lignes (une trame juste trop longue donne v_period_err)
--
-- Les erreurs H sont ignorees pendant que vsync est actif
-- (impulsions d'egalisation / dentelures de la trame).
--
-- sync_ok  = '1' apres OK_LINES lignes consecutives sans defaut.
-- err_count : compteur cumule des defauts (sature).
--
-- Valeurs par defaut : PAL entrelace, horloge 27 MHz
--   ligne 64 us = 1728 clk, impulsion H 4.7 us = 127 clk,
--   trame = 312 ou 313 lignes.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity DETECT_SYNCHRO is
    generic (
        H_PERIOD    : positive := 1728;
        H_TOL       : natural  := 16;
        H_WIDTH     : positive := 127;
        H_WTOL      : natural  := 12;
        V_LINES_MIN : positive := 312;
        V_LINES_MAX : positive := 313;
        V_MISS_MARGIN : natural := 8;       -- lignes de grace avant v_missing
        OK_LINES    : positive := 8;
        ACTIVE_LOW  : boolean  := true      -- polarite des synchros
    );
    port (
        clk          : in  STD_LOGIC;
        reset        : in  STD_LOGIC;
        hsync        : in  STD_LOGIC;
        vsync        : in  STD_LOGIC;
        h_period_err : out STD_LOGIC;
        h_width_err  : out STD_LOGIC;
        h_missing    : out STD_LOGIC;
        v_period_err : out STD_LOGIC;
        v_missing    : out STD_LOGIC;
        sync_ok      : out STD_LOGIC;
        err_count    : out STD_LOGIC_VECTOR(15 downto 0)
    );
end entity DETECT_SYNCHRO;

architecture RTL of DETECT_SYNCHRO is

    constant H_MAX_CNT : natural := H_PERIOD + H_TOL + 1;

    signal hs, vs        : STD_LOGIC;                     -- synchros actives haut
    signal hs_d, vs_d    : STD_LOGIC_VECTOR(2 downto 0) := (others => '0');
    signal h_cnt         : natural range 0 to H_MAX_CNT := 0;   -- periode H
    signal w_cnt         : natural range 0 to H_PERIOD  := 0;   -- largeur H
    constant V_LIMITE : natural := V_LINES_MAX + V_MISS_MARGIN;
    signal l_cnt         : natural range 0 to V_LIMITE + 1 := 0; -- lignes / trame
    signal h_seen, v_seen: STD_LOGIC := '0';              -- 1er front deja vu
    signal h_timeout     : STD_LOGIC := '0';              -- defaut deja signale
    signal v_timeout     : STD_LOGIC := '0';
    signal ok_cnt        : natural range 0 to OK_LINES := 0;
    signal errs          : unsigned(15 downto 0) := (others => '0');

    signal e_hp, e_hw, e_hm, e_vp, e_vm : STD_LOGIC := '0';

begin

    hs <= not hsync when ACTIVE_LOW else hsync;
    vs <= not vsync when ACTIVE_LOW else vsync;

    process (clk)
        variable hp, hw, hm, vp, vm : STD_LOGIC;
        variable h_rise, h_fall, v_rise : boolean;
        variable mask : boolean;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                hs_d <= (others => '0'); vs_d <= (others => '0');
                h_cnt <= 0; w_cnt <= 0; l_cnt <= 0;
                h_seen <= '0'; v_seen <= '0';
                h_timeout <= '0'; v_timeout <= '0';
                ok_cnt <= 0; errs <= (others => '0');
                e_hp <= '0'; e_hw <= '0'; e_hm <= '0'; e_vp <= '0'; e_vm <= '0';
            else
                hs_d <= hs_d(1 downto 0) & hs;
                vs_d <= vs_d(1 downto 0) & vs;

                h_rise := hs_d(2) = '0' and hs_d(1) = '1';
                h_fall := hs_d(2) = '1' and hs_d(1) = '0';
                v_rise := vs_d(2) = '0' and vs_d(1) = '1';
                mask   := vs_d(1) = '1';

                hp := '0'; hw := '0'; hm := '0'; vp := '0'; vm := '0';

                -- ---------- periode H ----------
                if h_rise then
                    if h_seen = '1' and h_timeout = '0' and not mask then
                        if h_cnt < H_PERIOD - H_TOL or h_cnt > H_PERIOD + H_TOL then
                            hp := '1';
                        end if;
                    end if;
                    h_seen    <= '1';
                    h_timeout <= '0';
                    h_cnt     <= 1;
                elsif h_cnt < H_MAX_CNT then
                    h_cnt <= h_cnt + 1;
                    if h_cnt + 1 = H_MAX_CNT and h_seen = '1' and not mask then
                        hm := '1';                 -- impulsion H manquante
                        h_timeout <= '1';
                    end if;
                end if;

                -- ---------- largeur H ----------
                if h_rise then
                    w_cnt <= 1;
                elsif hs_d(1) = '1' and w_cnt < H_PERIOD then
                    w_cnt <= w_cnt + 1;
                end if;
                if h_fall and h_seen = '1' and not mask then
                    if w_cnt < H_WIDTH - H_WTOL or w_cnt > H_WIDTH + H_WTOL then
                        hw := '1';
                    end if;
                end if;

                -- ---------- trame V (en lignes) ----------
                if v_rise then
                    if v_seen = '1' and v_timeout = '0' then
                        if l_cnt < V_LINES_MIN or l_cnt > V_LINES_MAX then
                            vp := '1';
                        end if;
                    end if;
                    v_seen    <= '1';
                    v_timeout <= '0';
                    -- en VGA le front V coincide souvent avec un front H :
                    -- cette ligne compte alors deja pour la nouvelle trame
                    if h_rise then
                        l_cnt <= 1;
                    else
                        l_cnt <= 0;
                    end if;
                elsif h_rise and l_cnt <= V_LIMITE then
                    l_cnt <= l_cnt + 1;
                    if l_cnt + 1 > V_LIMITE and v_seen = '1' and v_timeout = '0' then
                        vm := '1';                 -- impulsion V manquante
                        v_timeout <= '1';
                    end if;
                end if;

                -- ---------- bilan ----------
                if (hp or hw or hm or vp or vm) = '1' then
                    ok_cnt <= 0;
                    if errs /= x"FFFF" then
                        errs <= errs + 1;
                    end if;
                elsif h_rise and ok_cnt < OK_LINES then
                    ok_cnt <= ok_cnt + 1;
                end if;

                e_hp <= hp; e_hw <= hw; e_hm <= hm; e_vp <= vp; e_vm <= vm;
            end if;
        end if;
    end process;

    h_period_err <= e_hp;
    h_width_err  <= e_hw;
    h_missing    <= e_hm;
    v_period_err <= e_vp;
    v_missing    <= e_vm;
    sync_ok      <= '1' when ok_cnt = OK_LINES else '0';
    err_count    <= std_logic_vector(errs);

end architecture RTL;
