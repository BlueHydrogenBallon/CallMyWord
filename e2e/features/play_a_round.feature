# @three-players = needs three players; turn order is Petros, Giannis, Kostas
# Games use the English dictionary unless a scenario says otherwise.

Feature: Play a round
  Players take turns adding one letter to a shared fragment.
  Each letter adds its points to the pot. The first player to reach 50 points wins.

  Rule: Players build the fragment one letter at a time

    Scenario: A new game starts with an empty fragment
      When a game starts between Petros and Giannis
      Then the fragment is empty and the pot is 0
      And both players have 0 points
      And one of them is picked at random to go first

    Scenario: Adding a letter grows the pot and passes the turn
      Given a game between Petros and Giannis
      And the fragment is "COM" with a pot of 7
      And it is Petros's turn
      When Petros adds the letter "P"
      Then both players see the fragment "COMP" and a pot of 10
      And it is Giannis's turn

    @three-players
    Scenario: The turn goes round all three players
      Given a game between Petros, Giannis and Kostas
      And it is Petros's turn
      When Petros adds the letter "C"
      And Giannis adds the letter "O"
      And Kostas adds the letter "M"
      Then the fragment is "COM"
      And it is Petros's turn

    Scenario: A player cannot add a letter out of turn
      Given a game between Petros and Giannis
      And the fragment is "COM"
      And it is Giannis's turn
      When Petros tries to add the letter "P"
      Then the letter is not accepted
      And the fragment is still "COM"
      And it is still Giannis's turn

    Scenario Outline: Only letters from the game's alphabet are accepted
      Given a game between Petros and Giannis with the <dictionary> dictionary
      And it is Petros's turn
      When Petros tries to add the letter "<letter>"
      Then the letter is not accepted
      And it is still Petros's turn

      Examples:
        | dictionary | letter |
        | English    | Γ      |
        | Greek      | G      |

  Rule: The player who loses a round starts the next one

    Scenario: The loser starts the next round
      Given a game between Petros and Giannis
      When Petros loses the round
      Then a new round starts with an empty fragment and a pot of 0
      And it is Petros's turn

  Rule: The first player to reach 50 points wins

    Scenario: A player reaches 50 points
      Given a game between Petros and Giannis
      And Giannis has 44 points
      When Giannis scores 14 points
      Then the game ends
      And Giannis wins with 58 points

    @three-players
    Scenario: The highest score wins when two players reach 50 together
      Given a game between Petros, Giannis and Kostas
      And Petros has 49 points and Kostas has 47 points
      When Giannis loses the round and Petros and Kostas each score 3 points
      Then the game ends
      And Petros wins with 52 points

    @three-players
    Scenario: Turn order breaks a tie on the highest score
      Given a game between Petros, Giannis and Kostas
      And Petros and Kostas have 48 points each
      When Giannis loses the round and Petros and Kostas each score 3 points
      Then the game ends
      And Kostas wins, being next in turn order after Giannis

  # Bluff bonus = 30% of the pot, rounded down, with a minimum of 2 points.
  Rule: Running out of time gives every opponent the bluff bonus

    Scenario: A player runs out of time against one opponent
      Given a game between Petros and Giannis
      And the fragment is "COMP" with a pot of 10
      And it is Petros's turn
      When Petros's 60 seconds run out
      Then Giannis scores 3 points
      And the fragment is still "COMP" with a pot of 10
      And it is still Petros's turn, with a new 60 seconds

    @three-players
    Scenario: A player runs out of time against two opponents
      Given a game between Petros, Giannis and Kostas
      And the fragment is "COMP" with a pot of 10
      And it is Petros's turn
      When Petros's 60 seconds run out
      Then Giannis scores 3 points
      And Kostas scores 3 points
      And it is still Petros's turn, with a new 60 seconds

    Scenario: A player runs out of time before the first letter
      Given a game between Petros and Giannis
      And the fragment is empty
      And it is Petros's turn
      When Petros's 60 seconds run out
      Then Giannis scores 2 points
      And it is still Petros's turn, with a new 60 seconds

    Scenario: The bonus for a timeout wins the game
      Given a game between Petros and Giannis
      And Giannis has 48 points
      And the fragment is "COMP" with a pot of 10
      And it is Petros's turn
      When Petros's 60 seconds run out
      Then the game ends
      And Giannis wins with 51 points

    Scenario: A second timeout on the same turn counts as leaving
      Given a game between Petros and Giannis
      And the fragment is "COMP" with a pot of 10
      And Petros has already run out of time once on this turn
      When Petros's new 60 seconds run out
      Then Giannis scores another 3 points
      And Petros is treated as having left the game
      And Petros has 30 seconds to rejoin
