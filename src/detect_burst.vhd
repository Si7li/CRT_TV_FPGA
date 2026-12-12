-- ============================================================
-- DETECTION DU BURST (salve de chrominance)
--
-- Le burst PAL : ~10 periodes de la sous-porteuse 4.43 MHz sur
-- le palier arriere, ~5.6 us apres le debut de la synchro ligne.
-- Present -> signal couleur ; absent -> signal N/B.
--
-- Methode, dans une fenetre [WIN_START, WIN_START+WIN_LEN[
-- comptee en clk depuis le front avant de hsync :
--   - amplitude crete a crete (max - min) >= AMP_MIN
--   - nombre d'inversions de pente (|delta| > DEADBAND)
--     >= MIN_REVERSALS  (10 periodes -> ~20 inversions)
-- Les deux conditions -> burst present sur cette ligne.
--
-- Decision filtree (comme un "colour killer") :
--   color = '1' apres N_ON  lignes consecutives avec burst
--   color = '0' apres N_OFF lignes consecutives sans burst
--
-- Valeurs par defaut : echantillonnage 27 MHz (~6 ech./periode),
-- fenetre 5.6 us -> 151 clk, longueur 2.25 us -> 61 clk.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity DETECT_BURST is
    generic (
        W             : positive := 8;      -- largeur echantillons ADC
        WIN_START     : natural  := 151;
        WIN_LEN       : positive := 61;
        AMP_MIN       : natural  := 16;     -- crete a crete minimale
        DEADBAND      : natural  := 2;
        MIN_REVERSALS : positive := 8;
        N_ON          : positive := 4;
        N_OFF         : positive := 4;
        ACTIVE_LOW    : boolean  := true    -- polarite de hsync
    );
    port (
        clk         : in  STD_LOGIC;
        reset       : in  STD_LOGIC;
        video_in    : in  STD_LOGIC_VECTOR(W-1 downto 0);   -- video composite
        hsync       : in  STD_LOGIC;
        line_done   : out STD_LOGIC;        -- impulsion en fin de fenetre
        burst_line  : fpga/build.shfpga/build.shout STD_LOGIC;        -- resultat de la derniere ligne
        burst_amp   : out STD_LOGIC_VECTOR(W-1 downto 0);   -- crete a crete mesuree
        color       : out STD_LOGIC         -- decision filtree
    );
end entity DETECT_BURST;

architecture RTL of DETECT_BURST is

    constant WIN_END : natural := WIN_START + WIN_LEN;

    signal hs       : STD_LOGIC;
    signal hs_d     : STD_LOGIC_VECTOR(1 downto 0) := (others => '0');
    signal cnt      : natural range 0 to WIN_END + 1 := WIN_END + 1;  -- au repos
    signal x_prev   : unsigned(W-1 downto 0) := (others => '0');
    signal vmin     : unsigned(W-1 downto 0) := (others => '1');
    signal vmax     : unsigned(W-1 downto 0) := (others => '0');
    signal dir      : integer range -1 to 1 := 0;     -- pente courante
    signal revs     : natural range 0 to WIN_LEN := 0;
    signal done_r   : STD_LOGIC := '0';
    signal line_r   : STD_LOGIC := '0';
    signal amp_r    : unsigned(W-1 downto 0) := (others => '0');
    signal on_cnt   : natural range 0 to N_ON  := 0;
    signal off_cnt  : natural range 0 to N_OFF := 0;
    signal color_r  : STD_LOGIC := '0';

begin

    hs <= not hsync when ACTIVE_LOW else hsync;

    process (clk)
        variable x     : unsigned(W-1 downto 0);
        variable delta : integer;
        variable ndir  : integer range -1 to 1;
        variable amp   : unsigned(W-1 downto 0);
        variable found : boolean;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                hs_d <= (others => '0');
                cnt <= WIN_END + 1;
                x_prev <= (others => '0');
                vmin <= (others => '1'); vmax <= (others => '0');
                dir <= 0; revs <= 0;
                done_r <= '0'; line_r <= '0'; amp_r <= (others => '0');
                on_cnt <= 0; off_cnt <= 0; color_r <= '0';
            else
                hs_d   <= hs_d(0) & hs;
                done_r <= '0';
                x      := unsigned(video_in);

                if hs_d(1) = '0' and hs_d(0) = '1' then
                    -- front avant de hsync : on (re)lance la fenetre
                    cnt <= 0;
                elsif cnt <= WIN_END then
                    cnt <= cnt + 1;
                end if;

                if cnt = WIN_START then
                    -- debut de fenetre
                    vmin <= x; vmax <= x; dir <= 0; revs <= 0;

                elsif cnt > WIN_START and cnt < WIN_END then
                    -- dans la fenetre
                    if x < vmin then vmin <= x; end if;
                    if x > vmax then vmax <= x; end if;

                    delta := to_integer(x) - to_integer(x_prev);
                    if delta > DEADBAND then
                        ndir := 1;
                    elsif delta < -DEADBAND then
                        ndir := -1;
                    else
                        ndir := 0;
                    end if;
                    if ndir /= 0 then
                        if dir /= 0 and ndir /= dir and revs < WIN_LEN then
                            revs <= revs + 1;
                        end if;
                        dir <= ndir;
                    end if;

                elsif cnt = WIN_END then
                    -- fin de fenetre : verdict pour cette ligne
                    amp   := vmax - vmin;
                    found := amp >= AMP_MIN and revs >= MIN_REVERSALS;
                    amp_r  <= amp;
                    done_r <= '1';

                    if found then
                        line_r  <= '1';
                        off_cnt <= 0;
                        if on_cnt < N_ON then
                            on_cnt <= on_cnt + 1;
                            if on_cnt + 1 = N_ON then color_r <= '1'; end if;
                        end if;
                    else
                        line_r <= '0';
                        on_cnt <= 0;
                        if off_cnt < N_OFF then
                            off_cnt <= off_cnt + 1;
                            if off_cnt + 1 = N_OFF then color_r <= '0'; end if;
                        end if;
                    end if;
                end if;

                x_prev <= x;
            end if;
        end if;
    end process;

    line_done  <= done_r;
    burst_line <= line_r;
    burst_amp  <= std_logic_vector(amp_r);
    color      <= color_r;

end architecture RTL;
