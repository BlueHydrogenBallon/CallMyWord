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

  Rule: Running out of time costs the player their turn, and nobody scores

    Scenario: A player runs out of time against one opponent
      Given a game between Petros and Giannis
      And the fragment is "COMP" with a pot of 10
      And it is Petros's turn
      When Petros's 60 seconds run out
      Then nobody scores
      And the fragment is still "COMP" with a pot of 10
      And it is Giannis's turn, with 60 seconds to play
      And Petros is asked "Are you still there?" with a 30 second countdown

    Scenario: The opponent has played and the player is not back
      Given a game between Petros and Giannis
      And Petros ran out of time and is not back
      When Giannis adds a letter
      Then the game waits for Petros
      And Petros has 60 seconds to play once they are back

    Scenario: A player can't challenge their own letter
      Given a game between Petros and Giannis
      And Giannis added the last letter
      When Petros runs out of time
      Then it is Giannis's turn
      And Giannis can add a letter or call a word, but not challenge

    @three-players
    Scenario: The others play on as if the player is not there
      Given a game between Petros, Giannis and Kostas
      And Petros ran out of time and is not back
      When Giannis and Kostas each add a letter
      Then it is Giannis's turn, with 60 seconds to play

    @three-players
    Scenario: A player who is back plays on the same word
      Given a game between Petros, Giannis and Kostas
      And Petros ran out of time
      And it is Giannis's turn
      When Petros chooses "I'm back"
      Then it is still Giannis's turn, with their turn clock unchanged
      And Petros plays again after Kostas, on the same word

  Rule: The time to come back is shared over the whole game

    Scenario: The next timeout starts from what is left
      Given a game between Petros and Giannis
      And Petros ran out of time and came back after 12 seconds
      When Petros runs out of time again
      Then Petros has 18 seconds to come back

    Scenario: Losing a turn costs at least 10 seconds
      Given a game between Petros and Giannis
      And Petros ran out of time and came back after 1 second
      When Petros runs out of time again
      Then Petros has 20 seconds to come back

    Scenario: No time left to come back
      Given a game between Petros and Giannis
      And Petros has used up their 30 seconds
      When Petros runs out of time again
      Then Petros is out of the game at once
      And Giannis wins
