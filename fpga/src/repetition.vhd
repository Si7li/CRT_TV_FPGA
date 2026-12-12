-- ============================================================
-- REPETITION : repetition automatique d'un bouton
--   impulsion de 1 clk a l'appui, puis, si le bouton reste
--   enfonce, une impulsion apres DELAI clk et ensuite toutes
--   les PERIODE clk (comme une touche de clavier).
-- L'entree doit etre deja anti-rebond (niveau stable).
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity REPETITION is
    generic (
        DELAI   : positive := 10_000_000;   -- 0.4 s a 25 MHz
        PERIODE : positive := 2_000_000     -- 0.08 s : 12 pas par seconde
    );
    port (
        clk       : in  STD_LOGIC;
        niveau    : in  STD_LOGIC;          -- bouton (anti-rebond)
        impulsion : out STD_LOGIC
    );
end entity REPETITION;

architecture RTL of REPETITION is
    signal prec  : STD_LOGIC := '0';
    signal cnt   : natural range 0 to DELAI := 0;
    signal imp_r : STD_LOGIC := '0';
begin

    process (clk)
    begin
        if rising_edge(clk) then
            imp_r <= '0';
            prec  <= niveau;
            if niveau = '0' then
                cnt <= 0;
            elsif prec = '0' then           -- appui
                imp_r <= '1';
                cnt   <= DELAI - 1;
            elsif cnt = 0 then              -- maintenu : repetition
                imp_r <= '1';
                cnt   <= PERIODE - 1;
            else
                cnt <= cnt - 1;
            end if;
        end if;
    end process;

    impulsion <= imp_r;

end architecture RTL;
