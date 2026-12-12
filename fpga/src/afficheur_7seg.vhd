-- ============================================================
-- AFFICHEUR_7SEG : affiche une valeur 16 bits en hexadecimal
-- sur les 4 afficheurs multiplexes de la Nexys 3.
-- Segments et anodes actifs bas. seg(0..6) = a..g
-- eteint(i) = '1' : chiffre i eteint (zeros non significatifs)
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity AFFICHEUR_7SEG is
    generic (
        DIV_W : positive := 15              -- 2^15 clk par chiffre (1.3 ms a 25 MHz)
    );
    port (
        clk    : in  STD_LOGIC;
        valeur : in  STD_LOGIC_VECTOR(15 downto 0);
        eteint : in  STD_LOGIC_VECTOR(3 downto 0);
        seg    : out STD_LOGIC_VECTOR(6 downto 0);
        dp     : out STD_LOGIC;
        an     : out STD_LOGIC_VECTOR(3 downto 0)
    );
end entity AFFICHEUR_7SEG;

architecture RTL of AFFICHEUR_7SEG is
    signal div    : unsigned(DIV_W+1 downto 0) := (others => '0');
    signal seg_r  : STD_LOGIC_VECTOR(6 downto 0) := (others => '1');
    signal an_r   : STD_LOGIC_VECTOR(3 downto 0) := (others => '1');
begin

    process (clk)
        variable sel    : natural range 0 to 3;
        variable chiffre: STD_LOGIC_VECTOR(3 downto 0);
    begin
        if rising_edge(clk) then
            div <= div + 1;
            sel := to_integer(div(DIV_W+1 downto DIV_W));
            case sel is
                when 0      => chiffre := valeur(3 downto 0);
                when 1      => chiffre := valeur(7 downto 4);
                when 2      => chiffre := valeur(11 downto 8);
                when others => chiffre := valeur(15 downto 12);
            end case;

            an_r <= (others => '1');
            an_r(sel) <= eteint(sel);

            case chiffre is              --  gfedcba
                when x"0" => seg_r <= "1000000";
                when x"1" => seg_r <= "1111001";
                when x"2" => seg_r <= "0100100";
                when x"3" => seg_r <= "0110000";
                when x"4" => seg_r <= "0011001";
                when x"5" => seg_r <= "0010010";
                when x"6" => seg_r <= "0000010";
                when x"7" => seg_r <= "1111000";
                when x"8" => seg_r <= "0000000";
                when x"9" => seg_r <= "0010000";
                when x"A" => seg_r <= "0001000";
                when x"B" => seg_r <= "0000011";
                when x"C" => seg_r <= "1000110";
                when x"D" => seg_r <= "0100001";
                when x"E" => seg_r <= "0000110";
                when others => seg_r <= "0001110";   -- F
            end case;
        end if;
    end process;

    seg <= seg_r;
    dp  <= '1';
    an  <= an_r;

end architecture RTL;
